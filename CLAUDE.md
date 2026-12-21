# Repo rules

## Sirf latest version GitHub par (only the latest version of each EA)

- Har EA ki **sirf ek hi file** repo me rahe: uska latest, updated version.
- Jab kisi existing EA me changes, fixes ya updates hon, to **usi file ko update karo**
  (same file overwrite). Nayi copy mat banao jaise `EA_v2.mq5`, `EA_new.mq5`,
  `EA_25Nov.mq5`, `EA_fixed.mq5`.
- Agar EA ka naam/version badalna ho (rename), to purani file **delete** karo
  (`git mv` use karo) taaki repo me sirf naya naam rahe.
- Naam badalne par **sab jagah naya naam** update karo:
  - EA file ka naam, aur code ke andar EA ka naam (header, `#property`, panel / chart par dikhne wala naam)
  - Us EA ki presets (`.set`): file ke naam aur andar likha EA naam
  - Guide / book, README aur backtest files: unke naam aur unke andar likha EA naam
- Yahi rule us EA ki presets (`.set`), guide/book aur backtest files par bhi lagta hai:
  purane version ki files hata do, sirf current wali rakho.
- Purane versions git history me rehte hain; zarurat ho to wahan se nikal sakte hain.
  Isliye repo ke andar alag-alag version copies rakhne ki zarurat nahi.
- Naya EA banana (alag strategy) theek hai: woh nayi file hogi.
