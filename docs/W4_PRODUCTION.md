# W4 on production (Nov 28, 2026, Opus)

Source: `6_Count_Timings.bat` on Reef's PC through the production relay, 14:13 ET. Numbers only (reciter, surah, ayah, Quran Foundation's distinct timed word count). Compared with our W2 word count of each ayah's shown text (basmala split off ayah 1 except surahs 1 and 9), using a Python mirror of the splitter, not the Swift code. A mismatch means that ayah highlights at ayah level (rule W3). The app's extra position-gap check is not in these numbers.

| Reciter id | Name (from the API list, first 12 only) | Timed ayahs | Count mismatch | No word timings | Missing ayahs | Falls back |
|---|---|---|---|---|---|---|
| 1 | AbdulBaset AbdulSamad (Mujawwad) | 6236 | 634 | 0 | 0 | 634 (10.2%) |
| 161 | Khalifah Taniji | 6236 | 368 | 0 | 0 | 368 (5.9%) |
| 4 | Abu Bakr al-Shatri | 6236 | 224 | 3 | 0 | 227 (3.6%) |
| 2 | Abdul Baset Abdul Samad (Murattal) | 6236 | 182 | 0 | 0 | 182 (2.9%) |
| 168 |  | 6185 | 9 | 118 | 51 | 178 (2.9%) |
| 5 | Hani ar-Rifai | 6236 | 54 | 1 | 0 | 55 (0.9%) |
| 9 |  | 6236 | 47 | 0 | 0 | 47 (0.8%) |
| 3 | Abdur-Rahman as-Sudais | 6236 | 40 | 0 | 0 | 40 (0.6%) |
| 6 | Mahmoud Khaleel Al-Husary | 6236 | 23 | 0 | 0 | 23 (0.4%) |
| 12 |  | 6236 | 22 | 0 | 0 | 22 (0.4%) |
| 19 | Ahmed ibn Ali al-Ajmy | 6236 | 28 | 0 | 0 | 28 (0.4%) |
| 160 | Bandar Baleela | 6236 | 22 | 0 | 0 | 22 (0.4%) |
| 174 |  | 6236 | 16 | 0 | 0 | 16 (0.3%) |
| 10 |  | 6236 | 14 | 1 | 0 | 15 (0.2%) |
| 7 | Mishari Rashid al-Afasy | 6236 | 4 | 0 | 0 | 4 (0.1%) |
| 13 |  | 6236 | 6 | 0 | 0 | 6 (0.1%) |
| 158 | Abdullah Ali Jabir | 6236 | 6 | 0 | 0 | 6 (0.1%) |
| 159 | Maher al-Muaiqly | 6236 | 5 | 0 | 0 | 5 (0.1%) |
| 175 |  | 6236 | 4 | 0 | 0 | 4 (0.1%) |
| 173 |  | 6236 | 3 | 0 | 0 | 3 (0.0%) |
| 176 |  | 6236 | 3 | 0 | 0 | 3 (0.0%) |

Of 6,236 ayahs per reciter. 16 of 21 reciters fall back on 1% or fewer; above 3%: reciter 1 (10.2%), 161 (5.9%), 4 (3.6%).
