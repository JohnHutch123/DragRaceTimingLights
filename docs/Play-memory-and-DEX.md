# Google Play memory and DEX rules (from 15 Feb 2027)

Checked against Drag Tree v2.1.0 (versionCode 5), Delphi 13 (Studio 37.0), 9 Dec 2026.

Official sources:
- Announcement: https://android-developers.googleblog.com/2026/08/app-quality-memory-optimization-secure-onboarding.html
- Thresholds: https://support.google.com/googleplay/android-developer/answer/18852573

| Rule | What Google wants | Drag Tree | Result |
|---|---|---|---|
| Dynamic memory (anonymous RSS + swap), P90 | Apps on 4 GB phones under 2 GB in foreground, 1 GB in background (more on bigger phones; phones under 4 GB not measured) | Small FMX app, no images loaded, tens of MB | Pass |
| Bitmap memory, P90 | Under 200 MB in background, 400 MB cached | App holds no bitmaps of its own | Pass |
| DEX code optimisation | Apps with more than 10 MB of DEX code need at least 25% optimisation, shrinking and obfuscation | Was 17.1 MB (classes.dex 9.3 MB + classes2.dex 7.7 MB), 0% optimised, because Delphi runs D8 not R8 | **Fail, fixed by this change** |
| Zero-Tap sign-in (Apr 2027) | Apps with sign-in must restore it on a new phone | App has no sign-in | Not applicable |
| 16 KB page size (already in force) | Native .so files aligned to 16 KB | libDragTree.so LOAD segments aligned 0x4000 (16 KB) | Pass |

## The DEX fix

Delphi ships every Java library (AdMob, Firebase, Billing, Maps, Location, WorkManager and so on) ticked by default, and merges them all into the app's DEX. Drag Tree uses none of them.

`DragTree.dproj` now lists only `fmx.dex.jar` and the libraries it needs (the AndroidX core, fragment, activity, appcompat, biometric, lifecycle, Kotlin and okio chain, 41 of 99). That was worked out by reading which classes each library refers to. The kept set is about 9.2 MB before merging, so the built DEX should come out around 8.5 MB, under the 10 MB line, so the 25% rule no longer applies.

In the IDE this is the same as unticking libraries in Projects window > Target Platforms > Android 64-bit > Libraries.

## Check after building

1. Build Release for Android 64-bit, then look at `Android64\Release\DragTree.classes\`. classes.dex plus classes2.dex (if any) should total under 10 MB.
2. Run the app on a phone: start screen, a full run, Settings tabs, time slip Save, History. If it crashes on launch, a library is missing; tick it back.
3. After uploading the .aab, Play Console > App bundle explorer shows the DEX size and the warning should be gone.
