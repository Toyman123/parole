# How well does the guard decide?

Final score on 138 locked excuses (December 28, 2026, Apple's on-device model on a Mac). Ranges are 95% Wilson intervals.

| Version | Right answer | Opened when it shouldn't | Refused a good reason | Median time |
|---|---|---|---|---|
| Word rules only, first version | 44% (36-53) | 47% (22/47) | 12% (11/91) | <1 ms |
| Apple's AI deciding alone | 62% (53-69) | 28% (13/47) | 37% (34/91) | 1.1 s |
| AI plus rules, first version | 57% (48-65) | 32% (15/47) | 13% (12/91) | 0.4 s |
| **AI plus rules, now** | **80% (73-86)** | **13% (6/47)** | **8% (7/91)** | 0.8 s |
| Word rules only, now (phones without Apple's AI) | 70% (61-77) | 38% (18/47) | 3% (3/91) | 1 ms |

Against the AI alone, paired exact McNemar test: right answers p = 0.001; wrongful opens 28% to 13%, p = 0.12, so that part is not proven at this size.

## How it was made
- Three AI agents wrote 210 excuses for eight fixed days; 208 were left after removing repeats.
- Three other agents (two on one Claude model, one on another) labeled all 208 without seeing each other's answers. 203 were unanimous (Fleiss' kappa 0.97). They debated the other 5 until they agreed.
- Split before any scoring: 70 for improving the guard, 138 locked. The first version and the final one were each run once on the locked set. `frozen.txt` holds the checksums.

## Limits
- **About 19 of the 138 locked excuses had been seen** (excuses 1 to 30 were printed on screen before the guard was changed). Without them the final version scores 80% (95/119), opening 14% wrongly and refusing 6%, so the result is the same.
- The new word rules came after the locked set was first used. A second variant was tried on it, did worse (66%) and was thrown out, so 70% may be slightly flattering.
- **AI wrote and labeled everything.** No person has checked the labels. Similar models agree with each other easily, so high agreement doesn't prove the labels are right.
- Only 5 of the 208 are "ask", so that answer is barely tested.
- "No to 20 minutes, but take 5" counts as open, because he accepted the reason.
- The minutes he gives aren't scored.
- The locked set has now been used. Further changes need new excuses for a fair final score.

Run: `tools/eval.sh dev`, then `python3 eval/misses.py`.
