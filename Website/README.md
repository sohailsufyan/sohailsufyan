# Live Signal Board

Public Telegram channels ke signals live padhta hai, live gold/forex price se khud naapta hai ki TP laga ya SL,
aur achhe win rate wale channels ko upar dikhata hai. Ye **koi trade nahi lagata**.

## Chalana (Windows PC ya VPS)
1. [Python](https://www.python.org/downloads/) install karein ("Add to PATH" tick karein).
2. Ye `Website` folder PC par copy karein.
3. `start_windows.bat` par double-click karein. Browser me `http://localhost:8000` khulega.

Python me aur kuch install nahi karna. Window band karne par tracking ruk jati hai, isliye 24x5 ke liye VPS behtar hai.

**Mobile se dekhna:** Command Prompt me
```
set SITE_PASSWORD=apna-lamba-password
py server.py --public
```
phir mobile par `http://<PC-ka-IP>:8000` (username kuch bhi, password wahi). Ye sada HTTP hai, isliye sirf ghar ke WiFi
ya VPN par use karein; internet par kholne ke liye aage HTTPS lagana zaroori hai.

## Win rate kaise naapte hain
- SL se pehle TP1 = win. Poora trade TP1 par band maana jata hai. BUY ask par khulta aur bid par band hota hai (SELL ulta).
- 1R = entry se SL tak ka risk.
- "NOW" signal me price entry se SL-doori ke 25% tak aage nikal gayi ho tab bhi entry maani jati hai, warna price ke lautne ka intezaar.
- Ginte nahi: 3 min se purani post, entry se pehle TP/SL, 24 ghante me entry na mile, ya 5 min se bada price gap (server band raha).
- 5 din me TP/SL na lage to us waqt ke price par band.
- Channel baad me SL/entry badle to bhi **pehla** signal naapa jata hai; post par "edit hua" / "delete ho gayi" likha aata hai.
- Bina saaf SL ya TP wale signals chhod diye jate hain. "SL move karo", "ab close karo" jaise updates abhi nahi maane jate.

**"Achha" channel:** win rate 60%+ aur profit factor 1.1+. Pehle 20 trades tak `channels.json` ka purana record chalta hai
(kam se kam 100 trades ka), uske baad sirf humara naapa hua.

Jis channel me `"warning"` likha ho wo kabhi "achha" nahi mana jata (jaise paise double karne wale offer).

## Bina install wala version
`claude-page/index.html` claude.ai par private page ki tarah chalta hai aur viewer ke "Parallel Search" connector se data leta hai.
Wo sirf khule rehne par naapta hai; 24x5 tracking ke liye `server.py` hi sahi hai.

## Channel jodna
`channels.json` me line add karein aur server restart karein. Channel **public** hona chahiye (`https://t.me/s/<username>` khulna chahiye).
VIP/private channels nahi padhe ja sakte.

Price: gold/silver/forex Swissquote ki public feed se (spot), BTC Yahoo se (isme spread shamil nahi). Aapke broker ka price thoda alag ho sakta hai.

Test: `python -m unittest`
