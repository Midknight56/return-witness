# Testing Return Witness

Return Witness records what went out with a rental kit and what came back.

## Open it

- Web. Open https://return-witness.web.app in Chrome on a computer or phone.
- Android. Use Android 8 or newer. See **Install on Android** below.
- iPhone. There is no TestFlight link. Build the app from this repo on a Mac with Xcode, as **iPhone** in `README.md`
  says. It needs iOS 26 or newer. Model answers need your own Firebase config file in the build. Without a Mac, open the web link in Safari.

## Logins

No login is needed for this walk.

## Install on Android

1. Download the signed APK from the entry's file upload. An APK is the Android app file.
2. Open it from the download notice or from **Files**, then **Downloads**.
3. If Android asks, press **Settings** and turn on **Allow from this source**. Go back and open the file again.
4. Press **Install**, then **Open**. The first card says “Every part has its slot.”

## Test steps (web)

1. Take the tour. The first card says “Every part has its slot.” Press **Next** twice. The third card says “One packet you both sign.”
2. Set up your shop. Press **Start**. Enter `Pine Camera` in **Shop name**. Choose **Field camera kit** under **Starter kit**. Press **Start**. You are at **Desk**. Optional, to try the cloud kit comparison in step 7: press **More**, turn on **Cloud help**, answer the two questions, then press **Home**.
3. Check the eight parts. Press **Kits**, then **Field camera kit**. Under **Parts**, check for Camera body, Short lens, Battery charger, Lens cap, Carry strap, Lens hood, Mount plate and Foam case. Press **Cancel**, then **Back**.
4. Open a rental and check out the kit. Press **New rental**, then **Open rental**. Press **Type** and **Confirm** for each part. At Mount plate, press **Camera** first and choose a picture of a plate. If **What goes up** opens, press **Not now**. If the reader offers details, check them. Press **Type**, enter `Flat plate` in **Note**, then press **Confirm**.
5. Sign at checkout. Under **Staff**, press **Draw signature**, draw in the box and press **Done**. Repeat under **Renter**. Check for “Both signed.” Press **Done** below the two signatures.
6. Check back in. Press **Check back in**. Press **Type** for each part, then **Confirm**. For Camera body, enter `Small scratch by the grip` in **Note** and **Marks** before you confirm. For Battery charger, press **Missing** before you confirm. At Mount plate, check that its **Out picture** is still there.
7. See the pair board. **Pair board** opens on Camera body after the last part. Check its **Out** and **Back** records. The scratch is in **Back**. Press **Next** to see the other parts in kit order. If you turned on **Cloud help** in step 2, press **Compare kit** now and press **Send** in **What goes up**. **Compare kit** is there only until you close the rental.
8. Check the missing list. Press **Missing parts**. Battery charger shows “1 missing.”
9. Review the unsure mark. Press **Next**. Check that **Review marks** lists the scratch as **Unsure**. Leave it there.
10. Sign at return. Press **Next**. Under **Staff** and **Renter**, press **Draw signature**, draw and press **Done**. Check for “Both signed.”
11. Close and read the packet. Press **Close rental**. In **Return packet**, check that **Open items** lists Battery charger and the unsure scratch.
12. Find the rental in History. Press **Home**, then **History**. **Field camera kit** appears under **Closed rentals**.
13. Look through More. Press **More** and check that **Cloud help** is off. Open **What goes up**, then press **Back**. Open **Ledger**, then press **Back**. Press **Delete my data** to see what it would remove.

## What each AI path shows

| Path | When | What you see |
| --- | --- | --- |
| On the device | The model is ready | **Camera** can suggest details for a picture. Check them before you press **Confirm**. The answer shows **On this device**. |
| In the cloud | **Cloud help** is on and the request can go to the cloud | **What goes up** shows what would leave this device. Tick **I checked this image. It has no personal or confidential content.** if true. Press **Send**. The answer shows **In the cloud**. |
| No model and no signal | The app cannot read the picture | Press **Type** and enter a **Note**. **Confirm** saves it on this device. |
| Ledger | Any time | **More**, then **Ledger** shows which side answered and what is waiting. |

Open **More**, then **On device model** to check your device. Press **Get the model** if offered.

## More

- **Cloud help** is optional. Use **What goes up** to review what can be sent.
- **Delete my data** opens **Delete your data**. Stop there to keep the data. **Next** opens the last screen with **Type: Delete my data** and **Delete**.
- Reading marks from a note and **Compare part** use only the model on this device, so type the note by hand if the device has none.
- If the renter declines to sign, press **Close rental**. Enter `Renter declined to sign` in **Why are you closing without all signatures?**. Press **Close rental** again. The packet keeps the reason under **Reason for closing**.

## Android and iPhone

- Android. Enter a **Shop name** and press **Start my workspace**. Use **Kits** and **New kit** to make the eight part kit in step 3. At return, after “Both signed”, press **Done**, then **Close rental**. Use **More**, then **On device model** to check the model on the phone.
- iPhone. Build it from this repo (**iPhone** in `README.md`). Use **More**, then **On device model** to check whether the phone can use its own model. In Safari, use the web steps above and press **Type** to record details by hand if the browser cannot read a picture.
