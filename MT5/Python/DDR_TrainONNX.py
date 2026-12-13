"""
DDRecoveryScalperEA + ScalpSwingMasterEA - optional ONNX AI model trainer
=========================================================================

Both EAs replay their own setups every day and save the signals
(f0 .. fN features + label: 1 = the trail would start before a hedge):
    DDRecoveryScalperEA v1.04+ : <MT5 Common folder>\\Files\\DDR\\<symbol>_v104_samples.csv
    ScalpSwingMasterEA  v1.00  : <MT5 Common folder>\\Files\\SSM\\<symbol>_v100_samples.csv
The number of features is read from the file (DDRecovery: 71,
ScalpSwingMaster: 72), so the same script works for every EA version.
DDRecovery v1.04 changed feature 17 to the volatility ratio, so it writes
<symbol>_v104_samples.csv and loads only <symbol>_v104_model.onnx (an older
model is ignored; older versions wrote <symbol>_samples.csv).

This script trains a gradient-boosting model per file and saves it next to
it as <same name>_model.onnx (e.g. SSM\\XAUUSD_v100_model.onnx, the file
ScalpSwingMasterEA v1.00 loads; DDR\\XAUUSD_v104_model.onnx for
DDRecoveryScalperEA v1.04 / v1.05). An EA loads its model after its next
learning run (or when it is re-attached) and averages its probability with
the built-in AI.

Setup (once, on the PC / VPS where MT5 runs):
    1. Install Python 3.10+ from python.org (tick "Add python.exe to PATH").
    2. pip install numpy pandas scikit-learn skl2onnx onnx

Run (e.g. once a week):
    python DDR_TrainONNX.py                            (both folders: DDR + SSM)
    python DDR_TrainONNX.py "D:\\some\\folder\\SSM"     (only this folder)

A model is saved only if it beats the plain win rate on the newest 20% of
the signals (never seen in training). Otherwise the old model file is
removed, so the EA falls back to its built-in AI / setup statistics.
Past results do not guarantee future ones.
"""
import glob
import os
import sys

import numpy as np
import pandas as pd
from sklearn.ensemble import GradientBoostingClassifier
from sklearn.metrics import log_loss, roc_auc_score
from skl2onnx import to_onnx

MIN_ROWS = 1000  # fewer signals than this: no model
EDGE = 0.08      # "top pick" = probability >= plain win rate + this (same as the EA)
PARAMS = dict(n_estimators=200, max_depth=3, learning_rate=0.05, subsample=0.8, random_state=7)


def sample_folders():
    if len(sys.argv) > 1:
        return sys.argv[1:]
    appdata = os.environ.get("APPDATA", "")
    common = os.path.join(appdata, "MetaQuotes", "Terminal", "Common", "Files")
    return [os.path.join(common, "DDR"), os.path.join(common, "SSM")]


def export_onnx(clf, sample, out_path):
    onx = to_onnx(clf, sample, options={id(clf): {"zipmap": False}},
                  target_opset={"": 15, "ai.onnx.ml": 3})
    keep = [o for o in onx.graph.output if o.name != "label"]   # the EA reads only the probabilities [1, 2]
    del onx.graph.output[:]
    onx.graph.output.extend(keep)
    data = onx.SerializeToString()
    with open(out_path, "wb") as f:
        f.write(data)
    return data


def check_onnx(data, clf, X):
    try:
        import onnxruntime as ort
    except ImportError:
        return
    sess = ort.InferenceSession(data, providers=["CPUExecutionProvider"])
    out = sess.run(None, {sess.get_inputs()[0].name: X[:1]})
    diff = abs(float(out[0][0][1]) - float(clf.predict_proba(X[:1])[0][1]))
    print(f"  onnx check: {len(out)} output, shape {out[0].shape}, diff {diff:.2e}")


def train_one(csv_path, out_path):
    df = pd.read_csv(csv_path)
    # feature columns f0, f1, ... in their number order (the EA's NF decides how many)
    fcols = [c for c in df.columns if c.startswith("f") and c[1:].isdigit()]
    fcols.sort(key=lambda c: int(c[1:]))
    nf = len(fcols)
    if nf == 0 or "label" not in df.columns or fcols != [f"f{i}" for i in range(nf)]:
        print("  columns do not match (f0 .. fN + label expected) - skipped")
        return
    print(f"  {nf} features")
    cols = fcols
    X = df[cols].to_numpy(dtype=np.float32)
    y = df["label"].to_numpy(dtype=np.int64)
    n = len(y)
    if n < MIN_ROWS or y.min() == y.max():
        print(f"  only {n} signals or one result type - skipped")
        return

    split = int(n * 0.8)                  # rows are in time order: test on the newest 20%
    clf = GradientBoostingClassifier(**PARAMS)
    clf.fit(X[:split], y[:split])
    p = clf.predict_proba(X[split:])[:, 1]
    yt = y[split:]
    base = float(y[:split].mean())
    ll_model = log_loss(yt, p, labels=[0, 1])
    ll_base = log_loss(yt, np.full(len(yt), base), labels=[0, 1])
    auc = roc_auc_score(yt, p) if yt.min() != yt.max() else float("nan")
    top = p >= base + EDGE
    top_txt = f"{yt[top].mean():.1%} (n {int(top.sum())})" if top.any() else "none"
    print(f"  {n} signals, win rate {base:.1%} | test: log-loss {ll_model:.4f} vs plain {ll_base:.4f}, "
          f"AUC {auc:.3f}, top picks {top_txt} vs {yt.mean():.1%}")

    if not ll_model < 0.995 * ll_base:
        print("  no edge over the plain win rate - model NOT saved")
        if os.path.exists(out_path):
            os.remove(out_path)
            print("  old model removed")
        return

    clf = GradientBoostingClassifier(**PARAMS)
    clf.fit(X, y)                         # final model on every signal
    data = export_onnx(clf, X[:1], out_path)
    print(f"  saved {out_path}")
    check_onnx(data, clf, X)


def main():
    found = False
    for folder in sample_folders():
        files = sorted(glob.glob(os.path.join(folder, "*_samples.csv")))
        if not files:
            print(f"No *_samples.csv in {folder}")
            continue
        found = True
        print(f"== {folder}")
        for csv_path in files:
            sym = os.path.basename(csv_path)[: -len("_samples.csv")]
            print(f"{sym}:")
            train_one(csv_path, os.path.join(folder, f"{sym}_model.onnx"))
    if not found:
        print("Let the EAs run until their panel shows 'AI : ...' (learning done), then run this again.")
        return
    print("Done. The EAs load new models after their next daily learning run (or re-attach the EA).")


if __name__ == "__main__":
    main()
