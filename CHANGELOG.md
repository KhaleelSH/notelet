## 2.0.1

* An open `NoteletSheet` follows new `notes` and `configuration`, such as media and an accent color picked for the theme, and stays on the page it's showing. It used to keep the ones it opened with. Media whose source is unchanged keeps playing, and the sheet keeps its detents. `showNoteletSheet()` still shows the notes and configuration it was called with.
* An image or video's screen reader label says it's loading again when its source changes.

## 2.0.0

Follows version 2.0.0 of the Swift package.

* **Breaking:** `NoteletConfiguration.detents` replaces `sheetHeight` and `NoteletSheetHeight`. It takes a list of `NoteletSheetDetent`s: `.fraction()`, `.medium` and `.large`. Use `detents: [.fraction(0.85)]` instead of `sheetHeight: .standard`, and `detents: [.large]` instead of `sheetHeight: .full`.
* The bottom sheet opens at 85% of the height and drags up to the full height by default.
* New footer: the page indicator sits in the middle and the button is a circle with an arrow or a checkmark in the corner, leaving more room for the notes. `nextButtonLabel` and `doneButtonLabel` are now the button's screen reader label and tooltip.
* Only the current page shows, and swiping fades to the next one.
* Images and videos have a softer shadow and shrink in narrow windows, and their title and description are no wider than they are.
* Screen readers find the page indicator and the button's label as elements of their own, and can scroll the notes at any detent.

## 1.1.0

* Requires `material_ui` 1.6.0 or later and `shared_preferences` 2.5.6 or later.
* Adds a demo video to the README.

## 1.0.0

* Initial Flutter port of the Swift Notelet package: list, image and video notes (images and videos from the network or app assets), `NoteletSheet` and `showNoteletSheet()`, `NoteletConfiguration` (button and screen reader labels, accent color, sheet height), JSON decoding and `NoteletStorage`.
