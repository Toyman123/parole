# Parole

An iPhone app where a pixel prison guard holds your distracting apps. You tell him what you have to do today, then why you want an app, and he decides if your reason is good enough.

**Status:** a working demo. The guard, the on-device AI, goals, to-dos and memory of past days run on an iPhone. Real app locking is written but hasn't been tested on a phone yet, because it needs a paid Apple Developer account.

Try his backup word rules in the browser: https://troy-goetz.vercel.app/#parole

**How well he decides:** 80% right on 138 test excuses, against 62% for Apple's on-device AI deciding alone. AI wrote and labeled the excuses. Method, ranges and limits are in [eval/README.md](eval/README.md).

The code still calls the app "Guard". There are two versions:

- `Guard`: the real app. It locks apps through Screen Time, so it needs a paid Apple Developer account and a real iPhone.
- `GuardDemo`: same app without real locking. Runs in the simulator, or on your own phone with a free account.

## Commands
- `tools/build.sh` builds both.
- `tools/test.sh` runs all tests on two iPhone sizes. `tools/shots.sh big` saves the screenshots.
- `tools/eval.sh dev` scores him on the practice excuses.
- `tools/mac-ai.sh` scores the on-device AI on 40 excuses.
- `cd server && npm test` tests the Claude server.

## Who decides
1. Claude, through `server/`, if `GUARD_SERVER_HOST` in `project.yml` is set (host only, such as `example.vercel.app`).
2. Apple's on-device AI plus fixed rules, on iPhones with Apple Intelligence.
3. Word rules (`App/CueJudge.swift`), if neither answers. They let more excuses through, so the app tells people it works better on iPhone 15 Pro and newer. Scores are in `eval/README.md`.

`Verdict.checked` limits every answer. Messages about self-harm skip all of this and always point to 988.

## The day
- A day starts at 4 a.m. Locked apps stay locked until the person checks in.
- iOS can't open an app by itself. About a minute after the first pickup, `Monitor` sends a message. A 9 a.m. one is the backup.
- He asks for goals and what they put off once, then keeps 14 days on the phone (`App/Memory.swift`). Unfinished things carry over, and on the third day they block breaks.
- `App/DayPlan.swift` reads times ("essay by 5"), and `DaySense` limits every answer, including an AI's. He sets the time from how much work is left (`App/TaskSize.swift` estimates each task), what's close and what the app is for. On a full day, asking for a lot is a no with a smaller offer. The most he ever gives is 30 minutes.

## Before launch
- [ ] On a real iPhone: check the first pickup message arrives, and only once.
- [ ] Final name and bundle ID. The bundle ID can't change after publishing.
- [ ] Paid Apple Developer account, then ask Apple for the Family Controls distribution entitlement for the app and all three extensions.
- [ ] Test real locking, the block screen and relocking on a real iPhone.
- [ ] If Claude is used: deploy the server with `ANTHROPIC_API_KEY`, add App Attest and a shared request limit, ask people's permission before sending what they type, and list it in `Shared/PrivacyInfo.xcprivacy`, which currently says nothing is collected.
- [ ] Check Apple's rules on showing other apps' names and icons in App Store screenshots.
