# Drag Tree: answering Apple's App Review request

Apple asked for six things in the **Notes** box of **App Review Information**.
Part A is the text for the Notes box (items 2 to 6). Part B is how to make the
screen recording (item 1). Part C is how to attach it and resubmit.

This text describes version **2.0** (2.0.0): cars, the race down the track, time slips,
tabbed Settings, Race mode, handicap and the optional foot-sensor pedal input.

---

## Part A: text to paste into Notes

Copy everything between the two lines. It is about 3,800 characters, under Apple's 4,000 limit.

---

1. SCREEN RECORDING
A screen recording made on an iPhone running the latest iOS is attached to this submission. It starts with launching the app and shows a typical session: the Settings tabs, the Car screen, staging, the start tree, a reaction time, the race down the track with the time slip, a red light and the run history. There are no accounts, user content or purchases, so no login, deletion, reporting or purchase flows.

2. PURPOSE AND TARGET AUDIENCE
Drag Tree is a reaction-time trainer for drag racers. Every drag race starts with a "Christmas tree" of lights: amber lights, then green. The driver who reacts fastest to the green gains time, and a driver who leaves before the green gets a red light and loses. Drag Tree simulates the start tree on the phone with realistic Pro and Sportsman timing, staging beams and on-screen pedal pads, and shows the reaction time to a thousandth of a second. Version 2.0 adds a simulated race: after the launch, both cars run down the track using a physics model of the car the player sets up, and a time slip shows who won. It is for amateur, club and bracket drag racers and motorsport fans. It is a practice tool only and does not connect to or control any vehicle.

3. HOW TO USE THE APP
No account, login, setup or sample files are needed. Everything works offline from the first launch.
- Tap Start. Both cars roll up to the start line and the stage bulbs light.
- Touch and hold BRAKE. After a short random wait the tree lights: ambers, then green.
- Lift off BRAKE as soon as green lights. Your reaction time appears (for example 0.034). Lifting before green is a red light, which loses.
- In Elapsed time mode (the default) the cars then race to the finish line. The first to finish wins (reaction time plus elapsed time) and a time slip shows both lanes' reaction, 60 ft, 330 ft and finish times and speeds. Tap OK.
- History lists each run with best and average. Stop aborts a run, Clear wipes the history.
- The gear button opens Settings, with three tabs (tap Done to close):
  Tree: Pro or Sportsman, tree speed, start delay, lane, staging (Auto or Manual).
  Race: Mode (Reaction time or Elapsed time), race length (1/8 mile, 1000 ft, 1/4 mile), track (prepped, dry street, wet), units (metric or imperial), handicap (bracket racing dial-ins), and Car, which opens a screen to pick one of ten generic preset cars and change power, weight, drive, tyres and gearing.
  Pedals: Transmission (Auto, or Manual which adds a CLUTCH pad), Throttle (Auto, or Manual which adds a THROTTLE pad), and Pedal input (On-screen pads, or Foot sensors).
- The defaults need only the BRAKE pad and are the easiest way to review the app.
- Foot sensors is optional and needs no special hardware to review: it reads the B, T and C keys of any hardware keyboard (for example a Bluetooth keyboard) as brake, throttle and clutch, for racers who build pressure-pad pedals that act as a keyboard. Without a keyboard, leave it on On-screen pads.
Settings are saved on the device only.

4. EXTERNAL SERVICES
None. The app makes no network connections and uses no external services, data providers, authentication, payment processors, advertising, analytics or AI services. It uses no Bluetooth or other device connections itself; a keyboard is handled by iOS like any keyboard.

5. REGIONAL DIFFERENCES
None. The app works the same in every region and country. It does not use location.

6. REGULATED INDUSTRY OR THIRD-PARTY MATERIAL
Not applicable. No gambling, health or financial features, and no protected third-party material. All graphics are drawn by the app's own code and the icon was made by the developer. The preset cars use generic descriptions only (such as "Hot hatch" or "Twin turbo AWD sedan"), with no car brands, models or logos. No third-party music or video.

---

## Part B: making the screen recording on your iPhone

**Before you start**

1. Update the iPhone: **Settings > General > Software Update**, install anything offered. Apple wants the latest iOS.
2. Put the same build you are submitting on the phone. The simplest way is **TestFlight**: in App Store Connect open the app > **TestFlight**, add yourself as an internal tester, install the TestFlight app on the iPhone and install Drag Tree from it. (Running the app on the phone from Delphi also works, as long as it is the same version.)
3. Turn on **Do Not Disturb** (swipe down from the top-right corner, tap **Focus**) so no messages pop up in the video.
4. Check the Screen Recording button is in Control Centre: swipe down from the top-right corner. If you can't see a round button with a dot in a circle, tap **+** at the top left > **Add a Control** > search **Screen Recording** and tap it.

**Record (about 1 to 2 minutes)**

1. Go to the **Home Screen**, where the Drag Tree icon is.
2. Swipe down from the top-right corner, tap the **Screen Recording** button, and wait for the 3-second countdown. Swipe back up to close Control Centre.
3. Tap the **Drag Tree** icon to launch the app (Apple wants the video to start with this).
4. Tap the **gear**. Show each tab (**Tree**, **Race**, **Pedals**) slowly, open **Car**, flick
   through a few presets with - / +, then go back. Leave Mode on **Elapsed time** and
   Transmission and Throttle on **Auto**. Tap **Done**.
5. Tap **Start**, hold **BRAKE**, wait for the tree, lift off on green. Let the cars run to the
   finish and pause on the **time slip**, then tap **OK**.
6. Do two or three more runs. Make one a red light on purpose (lift off early).
7. Show the **History** list with the times.
8. Optional: turn on Manual transmission and throttle in the Pedals tab and do one run with the
   CLUTCH and THROTTLE pads.
9. Stop recording: tap the red pill or red clock at the top-left of the screen, then **Stop**.

The video is saved in the **Photos** app. Play it back to check it.

---

## Part C: attaching the video and resubmitting

**Get the video onto your Mac**
- **AirDrop**: in Photos open the video, tap **Share > AirDrop** and choose your Mac. It lands in Downloads.
- Or use iCloud Photos, which syncs it to the Photos app on the Mac.

**Attach it in App Store Connect** (on the Mac, in Safari or Chrome at appstoreconnect.apple.com)
1. **Apps > Drag Tree**, then click the **2.0** version under **iOS App** on the left.
2. Scroll down to **App Review Information**.
3. Paste the Part A text into **Notes** (replace what is there).
4. Under **Attachment**, drag the video file in (or click to choose it).
5. Click **Save** at the top right.

If the upload is refused (file too big), upload the video to iCloud Drive or Google Drive, make a share link that anyone can view, and replace the first sentence of section 1 with: `A screen recording made on an iPhone running the latest iOS is at this link: <your link>`.

**Resubmit**
1. Still on the version page, click **Add for Review** (or **Resubmit to App Review**) at the top right, then **Submit**.
2. Optional but helpful: open **App Review** on the left, open the rejection message and reply: *"I have added the requested information to the App Review Notes and attached a screen recording. Thank you."*

Review usually takes one to three days.
