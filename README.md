# Apartment

An iPhone app that shows Mark's apartment as a panorama. Tap a lamp in the photo (or anywhere in a room) and it switches the real light through Google's Home APIs. Live on/off state comes back from Google Home, so the photo always shows what's actually on.

## How it gets built

There's no Mac in the loop. GitHub Actions builds the app on its own Macs and uploads it to TestFlight.

- Google's Home SDK isn't public, so it lives as a file on this repo's **sdk** release (not in the code).
- Secrets (Settings → Secrets and variables → Actions): `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`.
- Team ID and Google OAuth client ID live in `project.yml`.
- Every push to `main` builds a new TestFlight version. You can also run it by hand from the Actions tab.

## Where things are

- `App/Layout.swift`: tap areas, light spots and glow positions, in panorama pixels.
- `App/HomeModel.swift`: Google sign-in, device list, live state, switching.
- `App/ApartmentApp.swift`: the screens.
- `App/Resources`: the panorama and the lit-up spots cut from the "lights on" photo.
