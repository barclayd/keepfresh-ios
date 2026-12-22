# Apple Watch

KeepFresh for Apple Watch is installed with the iPhone app. It shows what to use soon, the kitchen, the shopping list and shopping mode, and has widgets for the Smart Stack and watch faces. It needs watchOS 26; reordering and swipe actions outside a list use watchOS 27 when it's there.

## Where things live

| Folder | What it holds |
|--------|---------------|
| `WatchApp/` | The app's entry point: fonts, connection to the iPhone, one `KitchenStore` |
| `WatchWidgets/` | Widgets, their timeline and the button that puts an item in the basket |
| `Packages/Watch/Sources/WatchSync` | Passing the access token from iPhone to watch, and "something changed" back |
| `Packages/Watch/Sources/WatchKitchen` | The kitchen saved on the watch, changes waiting to be sent, pictures |
| `Packages/Watch/Sources/WatchUI` | Screens, components, colours and type |
| `App/WatchLink.swift` | The iPhone's side of the connection |

`WatchUI` depends on `WatchKitchen`, which depends on `WatchSync`. All three use the shared `Models`, `Network`, `Extensions` and `DesignSystem` packages. New screens go in `WatchUI/Screens` with a case in `Route`; new widgets go in `WatchWidgets` with a kind in `WidgetKind`.

## Signing in

The watch never signs in. Accounts are anonymous, so signing in on the watch would create a second, empty kitchen. It asks the iPhone for an access token, keeps it in its own Keychain until it expires, then asks again. The refresh token never leaves the iPhone, because using it in two places would sign one of them out.

With no token and no saved kitchen, the watch says to open KeepFresh on the iPhone.

## Without a connection

The kitchen is one JSON file in the watch's app group, with artwork beside it. The app and widgets both read it, so everything can be browsed offline. Opening, finishing and list changes show at once, wait in an outbox, and are sent in order when there's a connection. If the server refuses one, the watch fetches the kitchen again and says so. If it keeps failing on one for an hour while everything else works, that change is dropped the same way, so it can't hold up the rest.

Only the app saves that file. Ticking something off from a widget leaves a small note beside it, which the app collects when it next opens or refreshes, so neither can overwrite the other.

After the app closes it asks to refresh in the background, every hour, or every 15 minutes while something is waiting to be sent. That needs an access token that still works, because the watch can't always reach the iPhone from the background.

Ticking things off while shopping stays on the watch. Finishing the shop sends the whole basket in one request.

## Long names

Product names run to 79 characters in the UK data and 114 in the European data, with single words of up to 30 letters.

- `Product.displayName` removes the brand and size, which are shown separately.
- Rows allow three lines and grow to fit, which holds about 95% of real names on the larger watches. Longer names end in an ellipsis.
- On small watches, or with large text, a row's picture moves down beside the detail so the name gets the width.
- An item's own screen makes its picture and number smaller to fit two lines. Tapping the name shows all of it.
- Tiles, small widgets and watch faces use the category name, such as "Whole milk".
- Days left, dates and buttons are never squeezed to make room for a name.
- VoiceOver always reads the full name.

## Running it

Choose the `KeepFresh` scheme to install both apps, or `KeepFreshWatch` for the watch alone. Open KeepFresh on the iPhone once so it can answer the watch.

```bash
cd Packages/Watch
xcodebuild test -scheme Watch-Package -destination 'platform=watchOS Simulator,name=Apple Watch Ultra 4 (49mm)'
```

These tests need a watch simulator, so they aren't part of `PackageTests.xctestplan`.

## Before release, check on a watch

- Finish and open items, then confirm the iPhone shows the change.
- Turn on Airplane Mode on both, make changes, and confirm they're sent afterwards.
- Leave the iPhone behind for more than an hour. Changes should wait rather than fail.
- Finish a shop with something from the pantry, fridge and freezer, plus something with no place.
- Try the longest names in the largest text size on the smallest watch.
- Lower your wrist on Today and in a shop to check Always On.
- Add each widget to the Smart Stack and a watch face.
