"""config_private.json banata hai: dashboard ka random password. Yeh file GitHub par nahi jaati."""
import json
import secrets
from pathlib import Path

here = Path(__file__).resolve().parent
target = here / "config_private.json"
(here / "logs").mkdir(exist_ok=True)

if target.exists():
    print("config_private.json pehle se hai, kuch nahi badla.")
else:
    cfg = json.loads((here / "config_private.example.json").read_text())
    cfg["api_server"].update(jwt_secret_key=secrets.token_hex(32),
                             ws_token=secrets.token_urlsafe(32),
                             password=secrets.token_urlsafe(12))
    target.write_text(json.dumps(cfg, indent=2))
    target.chmod(0o600)
    print("Dashboard login  ->  user: admin   password:", cfg["api_server"]["password"])
