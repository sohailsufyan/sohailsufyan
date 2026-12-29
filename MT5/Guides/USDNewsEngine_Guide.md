# USDNewsEngine Guide

Sirf news alert deta hai. **Koi trade open / close / modify nahi karta.**

## Kya milta hai
| Alert | Kab |
|---|---|
| SUBAH / SHAM UPDATE | 08:00 aur 17:30 IST: agle 24 ghante ki HIGH impact USD news + pichhle 12 ghante ke result |
| US DATA | CPI, NFP, FOMC rate aate hi: Actual vs Forecast, USD STRONG / WEAK |
| LIVE NOW | High impact speech ka time (Trump, Fed chair, FOMC) |
| TRUMP POST | Truth Social post: Fed, tariff, war, dollar, BTC, gold wali. Baaki posts skip |
| FED / USD / TARIFF / WAR / GOLD / BTC | Reuters, CNBC, Bloomberg, AP (Google News se), InvestingLive, Fed, CoinDesk |

Har alert me **USD live 1h** bhi hota hai: dollar 1 ghante me asal me kitna hila.

## Install
1. `USDNewsEngine.mq5` ko `MQL5/Experts/` me copy karein, MetaEditor me **F7** (compile).
2. MT5: Tools > Options > Expert Advisors > **Allow WebRequest for listed URL**, ye 5 add karein:
   - `https://www.trumpstruth.org`
   - `https://news.google.com`
   - `https://investinglive.com`
   - `https://www.federalreserve.gov`
   - `https://www.coindesk.com`
3. Phone alert: Tools > Options > **Notifications**, enable karein aur MT5 mobile app ka MetaQuotes ID daalein.
4. EA ko **ek alag chart** par lagayein (jaise EURUSD M5). Ek chart par ek hi EA chalta hai. Do chart par mat lagayein, warna alert double aayenge.
5. PC / VPS aur MT5 chalu rehna chahiye. Panel par orange `!` line dikhe to wahi setting baaki hai.

## USD STRONG / WEAK kaise padhein
- **US DATA** ka result MT5 calendar se aata hai (Actual vs Forecast): sabse bharosemand.
- **Headline** ka STRONG / WEAK shabdon se andaza hai, galat ho sakta hai. Tariff aur war me aksar `USD NOT CLEAR` aata hai.
- Headline kuch aur bole aur `USD live 1h` ulta dikhaye, to market headline ko nahi maan raha.
- USD strong = aam taur par gold / BTC par neeche ka pressure. Hamesha nahi.

## Limits
- Har feed 60 second me check hoti hai, aur site khud bhi der se publish kar sakti hai. Pehla price spike aksar alert se pehle ho chuka hoga.
- Trump ki sirf video / photo wali post me text nahi hota, isliye uska alert nahi aata.
- Strategy Tester me nahi chalta (calendar aur WebRequest wahan nahi hote).
- MT5 phone par 1 minute me max 10 message bhejta hai, isliye alerts 7 second ke gap se jaate hain.
