<!--
SPDX-FileCopyrightText: 2026 Iva Horn
SPDX-License-Identifier: MIT
-->

# Design Decisions

A technical FAQ of the design and architecture choices behind Cirruscope, and the reasoning for each — from the maintainer's perspective.
It records *why* the project is built the way it is, complementing [AGENTS.md](./AGENTS.md), which covers *how* to work in the codebase.
It is the developer-facing counterpart to the public [FAQ on the website](./Website/support.html); where a decision also shapes the public story, such as supported platforms or features, that page carries the polished version.

Entries are edited freely.
This file is version-controlled, so its history lives in git — when a decision changes, the answer is simply updated or removed rather than annotated with its past.

## Why AppKit and not SwiftUI?

This is about the macOS app.
Cirruscope is a thin native frame around Nextcloud's web interface, so nearly all of that app's own user interface is macOS chrome: the menu bar, document-like web windows, the Dock menu, window restoration, and standard keyboard handling.
AppKit lets it reach all of that directly, whereas SwiftUI's macOS scene model abstracts exactly these away.
Two areas make the choice concrete rather than a matter of taste.

Nothing here argues against SwiftUI generally, and the iOS target uses it throughout: none of the reasoning below is about SwiftUI as a framework, only about what its scene model exposes of a Mac window.

**Window chrome and lifecycle.**
The web windows are a custom `NSWindow` subclass ([`macOS/Web/WebWindow.swift`](./macOS/Web/WebWindow.swift)) with a transparent, title-hidden, full-size-content title bar so Nextcloud's UI extends under the chrome — and the subclass then repositions the traffic-light buttons by hand (`standardWindowButton(.closeButton / .miniaturizeButton / .zoomButton)` in `repositionControlButtons()`), re-running on every relayout and stepping aside in the window's own, native fullscreen.
The same class overrides `performKeyEquivalent(with:)` to claim ⌃⌘S for "Show/Hide Sidebar" *before* the event reaches the embedded `WKWebView`, because Nextcloud Talk's own JavaScript would otherwise swallow it (issue #59).
Window state restoration is hand-written as well: `AppDelegate` is the `restorationClass`, each window encodes its URL through `encodeRestorableState(with:)` and carries a UUID identity, and at launch a window is restored only while credentials are stored.
The server's supported version is checked only after AppKit has restored them, and they are closed again if the server turns out to be unsupported or to have revoked those credentials.
Manipulating the standard window buttons, intercepting a key equivalent above the content view, and gating per-window restoration on app state all sit outside what SwiftUI's `WindowGroup`/`Window` scenes expose.

**The embedded web view.**
SwiftUI gained a native `WebView` and observable `WebPage` in macOS 26, but neither that release nor macOS 27 surfaces the WebKit APIs Cirruscope depends on.
Two the app uses today have no equivalent there:

- **Downloads.**
  Every transfer is driven through `WKDownloadDelegate` / `WKDownload` — choosing a non-clobbering destination in `~/Downloads`, observing its `Progress`, cancelling, and deliberately moving the delegate onto an app-wide `DownloadManager` so a transfer survives the window that started it ([`macOS/Downloads/`](./macOS/Downloads/)).
  `WebPage` ships no download support at all — no `WKDownload`, no download events — so the download manager would have nothing to attach to.
- **New windows from web content.**
  `WKUIDelegate`'s `webView(_:createWebViewWith:for:windowFeatures:)` ([`macOS/Web/WebViewController+WKUIDelegate.swift`](./macOS/Web/WebViewController+WKUIDelegate.swift)) turns `window.open()` / `target="_blank"` into a real new Cirruscope window when the destination is on the connected server's origin, and hands anything else to the system to open.
  `WebPage` exposes no `createWebViewWith`-style hook.

Where the new API *does* cover a need — navigation policy via `WebPage.NavigationDeciding`, JavaScript dialogs and the file-upload panel via `WebPage.DialogPresenting`, and even the JavaScript-to-native bridge through the `WKUserContentController` it still exposes — Cirruscope simply predates it and already leans on the mature `WKNavigationDelegate` / `WKUIDelegate` / `WKScriptMessageHandler` model.
But the download and new-window gaps are hard blockers, not conveniences, so hosting the web view in AppKit stays the right call.

## Why wrap Nextcloud's web interface in a `WKWebView` instead of building the UI natively?

Nextcloud's functionality — Files, Talk, Calendar, Mail, and every other app — lives server-side as web applications that evolve with each server release.
Reimplementing any of it natively would be an enormous, never-finished effort that would always lag the server and break as it changes.
And the payoff would be slight: the web interface already delivers the full feature set competently, so a native rebuild would spend disproportionate, frankly unreasonable effort duplicating what already works for barely any user-visible benefit.
Hosting the web interface in a `WKWebView` means Cirruscope always shows the real, current Nextcloud, and the native shell contributes only what the web UI *cannot*: OS integration such as downloads, notifications, the Dock badge, and system keyboard shortcuts.

## Why does a page's full screen button put the web view into WebKit's own window rather than the app's?

Because that is the only mechanism there is, and it happens to be the right one.
`WKPreferences.isElementFullscreenEnabled` is `false` for every embedded `WKWebView` — Safari opts in for itself, which is why Nextcloud Talk's "Full screen" button worked there and did nothing at all in Cirruscope until [`WebViewController.enableElementFullscreen()`](./macOS/Web/WebViewController.swift) turned it on (issue #84).
WebKit gates the DOM entry points on that same preference rather than rejecting the call, so with it off `Element.requestFullscreen` was not even defined and Talk, which tests for the function and only ever updates its own state from the resulting `fullscreenchange` event, failed silently and left nothing in the page's console to find.

Switching it on means WebKit takes the web view out of the app's view hierarchy, leaves a placeholder in its place, and moves it into a fullscreen window of its own.
So the Nextcloud interface itself becomes the full screen space, exactly as it does in Safari, rather than `WebWindow` entering `NSWindow`'s fullscreen with the page still inside it — and there is no public API to route `requestFullscreen()` into `toggleFullScreen:` instead, so the choice is that behaviour or none.

No native *interface* is adjusted around the transition, and none needs to be: everything the app draws for itself — the traffic-light placement, the window material, `stateOverlay`, and the themed backdrop — stays behind in the host window the web view leaves, and the last two are hidden for as long as a page is on screen anyway; `WebWindow.repositionControlButtons()`'s fullscreen guard is about the window's own fullscreen and is simply not involved.
Two things do have to survive the move, though, and neither is driven from the observation of `WKWebView.fullscreenState`: both are arranged to follow the web view wherever it goes, and that observation only logs each transition, so that the next report of a fullscreen button "doing nothing" is answerable from a log capture rather than from guesswork.

**Layout.**
WebKit carries the web view's frame and autoresizing mask into its fullscreen window and back, but not its constraints — removing a view from its superview destroys those.
The storyboard pinned the web view to its four edges with Auto Layout, so it arrived in the fullscreen window with no layout at all and froze at the size it had on entry: moving the fullscreen space to a larger external display resized WebKit's window and left the page rendering at the internal display's size.
The web view is therefore laid out by an autoresizing mask instead ([`WebViewController.makeWebViewResizeWithItsSuperview()`](./macOS/Web/WebViewController.swift)), which belongs to the view rather than to the superview that owns its constraints and so survives the round trip.
For a subview that simply fills its parent the two are equivalent, so nothing is given up.

**⌃⌘S.**
AppKit offers a key equivalent to the key window first, and while the page is fullscreen that window is WebKit's, not `WebWindow` — so `WebWindow.performKeyEquivalent(with:)` never sees the keystroke and issue #59's misbehaviour came straight back for the duration of a call.
The "Show/Hide Sidebar" menu item is no fallback either: its action targets the first responder, the responder chain of WebKit's window does not lead back to `WebViewController`, so nothing implements `toggleSidebar(_:)` there and AppKit disables the item without ever asking `WebViewController+NSMenuItemValidation` about it.

That leaves nothing native to intercept with, which is why [`SidebarShortcut.js`](./macOS/Scripts/SidebarShortcut.js) claims the keystroke from inside the page instead — registered on `window` in the capture phase at document start, so it is offered the event ahead of the page's own handlers wherever the page happens to live, and reports it back through a message handler.
A local `NSEvent` monitor was tried first and is the obvious native answer, since a monitor is offered a keystroke before any window is; it did not work, and the page-level listener has the further advantage of not depending on which window AppKit considers key at all.
The window override stays the ordinary path and the script the exception, rather than the script replacing both: while one of the app's own windows is key it claims the event before the page is asked, so the script never runs and no keystroke has to survive a round trip through JavaScript to reach a native action.

What the shortcut can *do* in fullscreen is a separate question: `SidebarToggle.js` clicks `.app-navigation-toggle`, and if the page in its fullscreen state does not offer that control then swallowing the keystroke — no sidebar, but no bogus download either — is the whole of the fix.

## Why does the Mac's accent color reach Nextcloud as one injected value the stylesheet re-derives, rather than as Nextcloud's own variables written from Swift?

Because Nextcloud's colors are computed server-side in PHP, and the arithmetic that produces them turns out to be expressible in CSS.
[`CommonThemeTrait`](https://github.com/nextcloud/server/blob/master/apps/theming/lib/Themes/CommonThemeTrait.php) derives a dozen custom properties from the configured primary color and emits ten of them as *literal* hex values, so overriding `--color-primary-element` alone — the obvious single lever — leaves every hover state, every text-on-primary color, and every light tint at the server's own color.
Overriding all twelve from Swift would mean reimplementing Nextcloud's color math in Swift and rebuilding the app every time the server renames a variable.

The mix and lightness functions behind those literals are ordinary sRGB operations, though: `Util::mix()` is a weighted average in gamma-encoded sRGB, which `color-mix(in srgb, …)` reproduces exactly, and `lighten`/`darken` are offsets of sRGB-HSL lightness, which is `hsl(from … calc(l ± n))`.
So Swift forwards a single accent color and [`Cirruscope.css`](./macOS/Cirruscope.css) re-derives the family, keyed off `--color-main-background` so the results self-correct across the server's light, dark, and high-contrast stylesheets.
Nextcloud's variable *names* then live in the file that already tracks its DOM, and adding another one is a stylesheet edit rather than a Swift change.

Two things resist that split and are handled natively for stated reasons.
A brightness flag crosses alongside the color because `--primary-invert-if-bright` and `--primary-invert-if-dark` hold the keywords `invert(100%)` and `no` rather than colors, and no CSS function turns a color into a keyword; the flag also supplies the sign of the hover step, which Nextcloud moves away from the text color.
And a data attribute gates the whole block rather than the stylesheet simply referencing the property, because CSS cannot test whether a custom property is set, and a `var()` reference to an unset one is invalid at computed-value time — which would strip `--color-primary-element` from the entire page instead of leaving the server's color alone.

The override is also scoped to the translucent appearance, not applied unconditionally.
Recoloring the interface is only appropriate once the page has already surrendered its own backgrounds to the native window material; with translucency off, what the user asked for is Nextcloud's theme exactly as the server sent it.
That gate lives in the stylesheet's selectors rather than in Swift so the setting switches live, and so the accent color that is forwarded stays current for the moment translucency is switched back on.

Keeping it current is the reason for [`AccentColorMonitor`](./macOS/AccentColorMonitor.swift), which watches two signals rather than the obvious one.
`NSColor.systemColorsDidChangeNotification` reports accent-color changes and is posted *after* AppKit has invalidated its own color caches, so `NSColor.controlAccentColor` already answers with the new value; key-value observing `NSApplication.effectiveAppearance` reports light/dark, which the color notification does not reliably cover.
The distributed `AppleColorPreferencesChangedNotification` is the path this deliberately avoids: it is receivable under the App Sandbox, but it arrives before that in-process cache is invalidated, so an observer of it reads the previous color, and it stopped reporting accent changes reliably on macOS 26.

Under "Multicolor" nothing is forwarded at all; see the next entry.

## Why does Nextcloud keep its own primary color while the macOS accent color is "Multicolor"?

Because "Multicolor" is the user leaving the accent color to each app, and for the Nextcloud interface the one that decides is the server's theming, not Cirruscope's brand.

AppKit answers `NSColor.controlAccentColor` with the app's own `AccentColor` asset under "Multicolor", so forwarding it painted Cirruscope's cobalt over the primary color the user or the administrator chose on the server ([#93](https://github.com/i2h3/cirruscope/issues/93)).
A chosen system accent color is still forwarded, because there the user has said what they want, and the translucent appearance exists to make Nextcloud look native.
Native AppKit chrome keeps the cobalt under "Multicolor", which is what the Human Interface Guidelines intend an app's accent color for.
Withholding needs nothing new in the page: the accent argument is `null`, the stylesheet's gate stays closed, and Nextcloud's own primary color family stays in force, exactly as for a color that cannot be expressed in sRGB.

"Multicolor" is recognized in [`WebAccentColor`](./macOS/Web/WebAccentColor.swift) by comparing `controlAccentColor` with the asset `NSAccentColorName` names, both resolved in the same appearance at the eight-bit precision the page receives, rather than by reading the global `AppleAccentColor` default.
That key is undocumented, its values have already grown beyond the eight colors, and reading what the system wrote falls outside the `CA92.1` reason the privacy manifest declares for reading user defaults.
The comparison also asks the exact question that matters: is the color AppKit hands back the app's own?
`MulticolorAccentColorOracleTests` reads the key all the same, as an oracle the app never consults, to measure that AppKit answers with the asset under "Multicolor".

The trade-offs accepted are that a custom accent color identical to the brand color at that precision counts as "Multicolor", and that an increased-contrast adjustment AppKit might make to the app's own color would defeat the comparison and forward the brand color, as 1.1.0 and 1.2.0 did.

## Why does removing the gaps square the content's outer corners but keep the one beside the sidebar?

Because the outer corners would sit on the window's edges, where a rounded corner is a cut rather than a shape, while the one beside the sidebar touches no edge and is part of the look.

With "Remove gaps around content" on, the content fills the window below the header, so every corner of the boxes Nextcloud frames it with lies on a window edge.
Those boxes clip what they contain to their corners.
The top-left one used to be kept, and once the sidebar was hidden the opaque content slid to the window's leading edge underneath it, so the window material showed through the cut ([#139](https://github.com/i2h3/cirruscope/issues/139)).
They therefore lose all four corners, which takes nothing visible away while the sidebar is shown, since the sidebar in front of that corner is transparent.

The corner between the sidebar and the content is a different one, the content's own.
In the Liquid Glass appearance it is what sets the content apart from the sidebar and the header, and the App Store screenshots show it, so it stays.
Nextcloud rounds it itself, and only while the sidebar is open beside the content, so [`Cirruscope.css`](./macOS/Cirruscope.css) leaves it to Nextcloud and only squares it beside a closed sidebar, where the content reaches the window's leading edge and the cut would be back.

Squaring every corner instead was tried.
It fixed the cut, but changed the look the screenshots record, and needed a line under the header to set the two apart again, so it was reverted to this.

## Why is macOS the product and iOS a side product?

Focus.
Cirruscope's value is deep, macOS-specific native integration, and doing that well for one platform with a single maintainer is already a full effort.
Nextcloud already ships its own iOS client, so the gap Cirruscope fills is on the Mac.
The macOS app is therefore what ships on the Mac App Store and where the attention goes.
The iOS app is a real side product beside it, worked on now and then rather than driven to a date: no release is planned or scheduled, and the near-term goal is a prototype usable enough to judge the experience it offers.
Being a side product does not make it a placeholder: it has to build, behave correctly and be localized like any other target, and a change that breaks it is a broken change.

The iOS app target also exists for two reasons of its own, neither of which depends on what the app does.
Xcode cannot render a widget extension in its Previews canvas from a macOS target — Apple's own documentation says previews support iOS and watchOS widgets and points macOS widgets at the debugger instead — so designing widgets at all needs an active iOS target, and widgets are wanted on the Mac.
And having a second target compile the same folders is the only thing that keeps `Core/` and `Cirruscope/` honest about what is genuinely platform-neutral; without it, "shared" is an assertion nothing checks.
That is why a change to either shared folder is built and tested against the iOS app as well as the Mac app.

What the app does today is sign in through Nextcloud's Login Flow v2, restore its account from the Keychain at launch, and present the web interface signed in, signing back in silently when the browser session behind it lapses and revoking the app password on the server when the user signs out.
It lists the server apps as the navigation bar's title menu and, on an iPad, in the View menu of the menu bar, posts the server's notifications to Notification Center from a background refresh, keeps the unread count and the icon badge current while it is in front, and gives a call in Talk the camera and the microphone.
It persists the account's data through the same SwiftData stack as the Mac app, and offers the same App Intents and Spotlight results over it.
The consequence for the codebase is the part that carries design weight, and it is why this entry says so: shared code is organized for two consumers by default rather than generalized on demand, which is what `Core/` and `Cirruscope/` are for and why domain logic landing in `macOS/` is the choice that needs an argument.
None of this changes the public story, and deliberately so: the [FAQ on the website](./Website/support.html) and its German, French and Spanish translations still answer "Will there be an iOS or iPadOS version?" with "Not right now", because this entry describes how the work is organized, not what has been promised.

That the two apps share one bundle identifier is deliberate too, and is what App Store Connect requires to offer them as a single app record rather than two unrelated listings.
Provisioning profiles are per platform even so, and no target names one: automatic signing creates and selects a profile for each platform a target is built for, the widget extension's two included, and refuses a profile named by hand once a team is set.

## Why does the iOS app require iOS 27 while the Mac app still runs on macOS 26?

Because the iOS app has not been released, so nobody is left behind by raising it, while the Mac app has users on macOS 26.
Every availability branch costs a second code path that has to be written, kept correct and tested on an older system, and for an unreleased side product that cost buys nothing.
Building on iOS 27 alone lets the iOS app use what it introduced directly, such as a toolbar item without its padding for the account's picture.

The Mac app keeps macOS 26, so shared code that uses something newer still gates it on macOS, as the Spotlight indexing descriptions do.
The cost accepted is that the iOS app, and its test run, need a device or Simulator on iOS 27 or newer.

## Why one widget extension for both platforms, and not one per platform?

Because there is nothing platform-specific to separate.
A widget is WidgetKit and SwiftUI on both platforms, and Apple ships a multiplatform app-extension template built for exactly this: one target with `SDKROOT = auto` and both platforms in `SUPPORTED_PLATFORMS`, which each app then embeds built against its own SDK.
Even `#Preview(as:widget:)` compiles on macOS — what macOS lacks is the canvas rendering it, which is what the iOS app target is for.

The alternative was two targets, and the argument against it is the one this project already learned the expensive way: two near-identical targets drift.
Xcode writes its template's build settings into each target rather than into an xcconfig, so a second copy is a second set of settings to keep aligned, a second bundle identifier and App ID to register, a second asset catalog and String Catalog, and a second set of `REUSE.toml` annotations.
The iOS app target had drifted on five settings within days of being created, one of which would have failed App Store validation.

The trade-off accepted is that genuine platform differences now live inside one target instead of being separated by construction: `[sdk=…]`-qualified assignments in `Widgets/Widgets.xcconfig` for build settings, and `#if os(…)` in source for anything WidgetKit exposes on only one platform.
That is a smaller cost than it looks, because those differences are rare — so far the runpath search paths and one `#if os(macOS)` choosing the scale the widget's header is drawn at — and a qualified assignment states the difference in one place, where a duplicated target leaves it implicit in two.

## Why is there a `Core/` folder as well as `Cirruscope/`?

Because Xcode's synchronized folders are all-or-nothing, and an app extension wants less than an app.
A folder listed by a target contributes every file it holds to that target; the only lever is `membership-exceptions`, which is a deny list.
So if the widget extension listed `Cirruscope/`, every file later migrated there — as macOS code is generalized for iOS reuse — would silently join the extension too, and each one not wanted would need an exclusion added by hand.
Forgetting one either bloats the extension, which nothing reports, or breaks its build.

`Core/` inverts that default: it holds only what has no UI-framework dependency, and is therefore safe in an app extension, and what an extension could conceivably use; the two apps and the extension all list it.
`Cirruscope/` holds the rest of what the two apps share, and only they list it: their bundle identity and configuration, and the code that fails either of `Core/`'s tests — sign-in, the decisions and scripts both web views share, the SwiftData stack and the App Intents layer.
The cost is that a new shared file has two plausible homes, and the build catches only one wrong choice between them: a file the widget needs breaks the widget's build from `Cirruscope/`, where the widget cannot see it.
Neither of `Core/`'s tests is checked for the author.
An unguarded `import AppKit` or `import UIKit` fails from either folder alike, since the two apps compile both folders for both platforms, and a guarded one compiles into the extension as well.
A file put in `Core/` that the extension has no use for compiles into it without complaint too, the strings it localizes included, which is why both tests have to be applied by hand.
The alternative shapes — a deny list that grows forever, or a local Swift package with `public` annotations on every shared symbol — were both judged worse, and the package is declined even though the shared surface holds the SwiftData stack and the App Intents layer.
What a package would buy is an enforced boundary; what it would cost is `public` on every shared symbol for two consumers inside one project, plus a second build product to keep signed and versioned.
The boundary it would enforce is one the synchronized folders already enforce for free: `Core/` is listed by the widget extension and `Cirruscope/` is not, so a file's folder already decides what compiles it.
Revisit this if a third consumer appears that wants a different subset again.

## Why Apple platforms only (no Windows or Linux)?

The entire point of the project is being deeply native to Apple's platform technologies.
A Windows or Linux version would not be a port — it would be a separate project built from the ground up, sharing essentially none of the native integration that gives Cirruscope its reason to exist.
That is out of scope for the resources available, and on Linux especially, Nextcloud's own web interface already works well in any browser.

## Why SwiftData with value-type DTOs behind a main-actor store?

Persistence uses SwiftData rather than Core Data or a third-party store, for a modern, first-party model with low ceremony and an explicitly versioned schema.
Because the app builds with complete strict concurrency, `@Model` objects are never passed across actor boundaries: a single main-actor store is the sole gateway to the container and hands out `Sendable` value-type data transfer objects, so the rest of the app works with safe, inert value types rather than live managed objects.
See the persistence layer for the store and schema.

## Why are the persistence and App Intents layers in `Cirruscope/` and not `Core/`?

Because `Core/` is compiled into the widget extension and neither layer has anything to do there.

The folder rule asks two questions in order: can this live without AppKit and UIKit, and would the extension ever want it?
The SwiftData stack passes the first — the store's parts that need AppKit, the shortcut reads comparing through `ShortcutMatching` and the Mac's `shared` instance that is handed `AppDelegate`'s reserved-shortcut lookup, live in `macOS/Persistence/`, but the stack itself is Foundation and SwiftData — and fails the second.
A widget that showed persisted data would be a second live process opening the same store, free to race `CirruscopeMigrationPlan` across a schema change, and this project has already decided the widget fetches its activity from the server rather than reading what the app stored.

The App Intents layer fails the second question more concretely still, and the cost is measurable rather than theoretical: a String Catalog is a per-target resource, so an entity and an intent compiled into the extension would extract their every user-facing string into `Widgets/Localizable.xcstrings` as well — a third copy of the 44 keys the layer contributes to each app's catalog, 42 of them to translate into German, French and Spanish, for strings a widget never shows.

So both live in `Cirruscope/`, which the two apps list and the extension does not.
The value snapshots of what a server offers — its apps, conversations, notes, collectives and pages — are in `Core/`: a widget listing any of them is plausible enough that the snapshots should stay reachable from it even while the store that vends them is not.

## Why is every shipped schema frozen into nested model copies?

Because a versioned schema that points at the app's live models does not describe a store — it describes whatever the code happens to look like today, and the two stop agreeing the moment a model changes.

`SchemaV1` was frozen in the change that introduced `SchemaV2`: its `Account`, `ServerApp` and `AppShortcut` are copies nested inside the enum, so `Schema.Version(1, 0, 0)` means exactly what `1.0.0` wrote and nothing else.
`SchemaV2` was not frozen when `1.1.0` shipped it.
It named the live top-level types, which was correct only for as long as nobody edited them — an accident, not a property.
The failure it invites is quiet and total: `CirruscopeMigrationPlan`'s `SchemaV1` → `SchemaV2` stage recreates each keyboard shortcut after the `AppShortcut` → `KeyboardShortcut` rename, and it did so by fetching the *live* `ServerApp` and inserting a *live* `KeyboardShortcut`.
Add a property to either model and that stage would be reading a `1.0.0` store through a shape it has never had.
Keyboard shortcuts are what a user records one at a time, nothing re-fetches them from the server, and they are the rows that stage carries across by hand, so getting it wrong loses exactly what cannot be recovered.

So the rule is now uniform, and it has two halves.
**A schema that has shipped is frozen** — its models become nested copies, its version identifier never moves again, and every migration stage addresses `SchemaV{n}.Model` rather than the bare name.
**Exactly one schema is live at a time**, the newest, and it references the top-level models so that `AppDatabase.schema` registers the types every `FetchDescriptor` in the app actually names.
That second half is why freezing and succeeding are one change rather than two: the moment `SchemaV2` stopped naming the live models, something had to, or the container would have registered models no fetch could reach.

`SchemaV3` was that one live schema until `1.2.0` and `1.2.1` shipped it, and it was frozen in the change that introduced `SchemaV4`.
It was introduced to give the freeze of `SchemaV2` a successor to hand the live types to, and it also registers `TalkConversation`, `ServerNote`, `ServerCollective` and `ServerCollectivePage`, which SwiftData infers on its own.
It moved the keyboard shortcuts and the appearance settings out of the account as well, which it cannot infer.
That move goes through an intermediate schema, `SchemaV2_1`, frozen from the start: a lightweight step adds an empty `appID` column and an empty `DevicePreferences` entity, and a custom step writes each shortcut's app identifier and the appearance choices into them and saves, all before the schema change that drops the relationship and the account's attributes.
The first stage's recipe, capturing in memory and recreating afterwards, would have held the one thing a user cannot get back only in a process that might die before writing it, and a failed open would have quarantined a store that no longer contained it.
`SchemaV4` is the one live schema now.
It adds who the account signs in as to `Account`, two optional attributes SwiftData infers, so a lightweight stage reaches it.
It is where the next model or property goes — until a build carrying it ships, at which point it is frozen and `SchemaV5` is created in the same change.

The version identifier of `SchemaV2` was deliberately *not* bumped when it was frozen.
Stores in the field carry `2.0.0`, and the models nested into it are byte-for-byte the live models at the `1.1.0` tag, so the identity it claims is the identity those stores have.
Freezing after the fact is only safe because that was checked rather than assumed; it would not have been safe a single model edit later, which is the whole argument for the rule.

The frozen copies keep the live models' entity names, since that is how a migration recognizes them, and that has a cost in a process opening more than one container.
SwiftData resolves a model by its entity name across the whole process, and opening a container over one schema can leave an object of another schema with the same names unsaveable, aborting the process.
The app never meets it, opening one container per process, always through the migration plan.
The test process opens one per case and seeds stores through the frozen copies, so every suite opening a container takes its turn through one shared trait rather than running beside the others; see [Documentation/Testing.md → Testing the account store](./Documentation/Testing.md#testing-the-account-store).

## Why does the store keep every failed copy instead of overwriting the last one?

Because the run most worth recovering is the first one that failed, and overwriting destroyed exactly that.

When `AppDatabase` cannot open the store it moves the files aside rather than deleting them, then rebuilds.
That is the right shape: most of the store is reconstructible — the apps, the theming, the server version, and the conversations, notes and collectives all come back from the server once the app is talking to it again, which on the Mac takes a fresh sign-in, since the server address was in the store too and the Mac decides from the store whether it is signed in — so recovering beats crash-looping, while what the user set up on the device, the keyboard shortcuts and the appearance settings, stays on disk.
But the quarantined copy used one fixed name, and the move removed anything already sitting there.
A store that failed to open twice therefore ended with the second failure's copy, made *after* the first rebuild had already replaced the user's data with an empty store — so the rescue copy was of nothing, and the real one was gone.

Later passes now land on `.quarantine-2`, `.quarantine-3`, and so on.
The plain `.quarantine` is kept for the first pass because that is the case that essentially always happens.
The search is bounded at ten: more quarantined copies of one store is not a state worth generating, and stopping there is what keeps this from becoming an unbounded loop on a directory the app cannot write to anyway.

## Why must every build be signed with a real team and the App Group?

Because the apps and the widget extension share their data through the App Group container — the store, the cached assets and the widget's last good feed — and a build that cannot reach it is not the product.

The project used to sign ad-hoc by default, so that a fresh clone, a fork and a GitHub runner could build with no Apple Developer account, and treated the unreachable container as a degraded state, opening the store and the asset cache in the app's own container instead.
That fallback hid exactly the failure it should have exposed.
The entitlements were named only in the gitignored `Local.xcconfig`, which a clean clone does not have, so build 50 of `1.2.0` reached TestFlight with neither the App Group nor the Keychain access group in the app or the extension.
So, it turned out, had `1.1.0` reached the App Store, and so every `1.1.0` user's keyboard shortcuts and appearance choices are in a store in the app's own container, which no build had ever reported as anything but normal.

Every build — Debug, the tests and Release alike — therefore signs automatically with a real team, the two apps and the widget extension always carry the entitlements, and nothing falls back.
The tracked configuration names the maintainer's team, which is no secret, being in every binary it signs.
The store such a build left in the app's own container is moved into the App Group container on the first entitled launch, once, quarantining whatever was there under its name, because for everybody updating from `1.1.0` it is the store holding the only things nothing can fetch again.

The costs are accepted because each is smaller than shipping that again.
A contributor needs an Apple ID signed in to Xcode, though not a paid membership: a free Apple Developer account provisions every capability the app uses, the App Group included, even if a profile it makes for a physical iPhone expires after about a week.
They set their own team and base bundle identifier in `Local.xcconfig`, because the shipping identifiers and the App Group derived from them are registered to the maintainer's team.
And a pull request from a fork no longer gets a build or test run on GitHub, whose runner has no team and could make only the build the project no longer supports; Xcode Cloud, which builds from a clean clone with the tracked team and entitlements, is the CI, and the maintainer runs it before merging.

There is deliberately no build-time script checking that the entitlements were embedded.
With the team and the entitlements in the tracked configuration, Xcode either embeds them or fails while signing, so a script would only repeat that check.
Getting past it takes a deliberate override — `CODE_SIGNING_ALLOWED=NO` or `CODE_SIGN_IDENTITY=-` on the command line or in a `Local.xcconfig`, or an empty `CODE_SIGN_ENTITLEMENTS` on the command line or in a `Local.xcconfig` inside a target folder — and such a build of either app now traps at launch rather than running degraded, which nobody can mistake for success.

Carrying the entitlements is also what lets the Mac keep its credentials where the widget can read them, which the next entry explains.
See [AGENTS.md → Building and Signing](./AGENTS.md#building-and-signing) for the rules and [Documentation/BuildingAndSigning.md](./Documentation/BuildingAndSigning.md) for the mechanics.

## Why are the credentials in the data-protection Keychain on the Mac as well?

Because the file-based Keychain, where the Mac kept them before, asks before it lets the widget read them, and asks again after every sign-in.

Updating a Mac from the App Store's `1.1.0` to TestFlight's `1.2.0` showed two Keychain prompts, one for the app and one for the widget extension inside it.
The file-based Keychain, which Keychain Access shows as the login keychain, gives every item a list of the programs trusted to read it.
The app creates the item, so the list names the app alone, and the widget extension is a program of its own with a signature of its own, so it is met with a prompt.
A sign-in replaces the item, so the prompt would have come back after every one, for every App Store user who adds the widget, and a Deny leaves the widget unable to read the credentials at all.
The Keychain access group the app and the widget share does not help there, because the file-based Keychain ignores `keychain-access-groups`.
The app's own prompt was TestFlight's alone: the `1.1.0` item names the app by a requirement that only an App Store or Developer ID signature meets.

Every query over the credentials in the data-protection Keychain therefore sets `kSecUseDataProtectionKeychain` to `true`, on both platforms.
[`Keychain`](./Core/Account/Keychain.swift) builds its own in one place, and the move out of the file-based Keychain sets the flag to `true` on its two as well, so none leaves it out.
iOS has no other Keychain, so nothing changes there.
In the data-protection Keychain, who may read an item is decided by the access group in the entitlements, and the apps and the widget extension name the same group, so the widget reads what the app stored without anybody being asked.
That depends on every build carrying its entitlements, which is why it could not be done while a build could ship without them.

On the Mac the flag is set one way or the other and never left out, because leaving it out does not mean the file-based Keychain.
Measured in an entitled process, a query that leaves it out searches both Keychains, and a deletion that leaves it out deletes from both.
Setting it to `false` addresses the file-based Keychain alone, and setting it to `true` the data-protection Keychain alone.
A first version of the move left the flag out, and so deleted the copy it had just made.
[`FileBasedKeychainMoveTests`](./macOSTests/Account/FileBasedKeychainMoveTests.swift) now measures that fact rather than leaving it to belief.
Every query that addresses the file-based Keychain on purpose therefore sets the flag to `false` explicitly: the question whether it still holds anything, a sign-out's second deletion, and every query the move makes of the file-based Keychain.
The move's own two queries over the data-protection Keychain, whether it already holds a credential and the write of each copy, set it to `true`.

The credentials already stored are moved across by the Mac app, which is the one program the old items trust.
[`Keychain+FileBasedKeychain`](./macOS/Persistence/Keychain+FileBasedKeychain.swift) does it at launch, before window restoration or anything else reads a credential.
The credential itself is the same before and after, so a move that succeeds leaves the account signed in.
An item is deleted from the file-based Keychain only once its copy is in place, so a launch that cannot move it leaves it where it was.
The app then asks for a sign-in without signing out, deleting nothing, and the next launch tries the move again.
Once the data-protection Keychain holds any credential at all, every file-based item is deleted without being copied, whichever server it names.
The credential there is the newer one, and copying another server's leftover beside it would leave two accounts where the app supports one.
An App Store update moves the credentials without a prompt.
A TestFlight build is asked during the move, because its signature is not the one the item's list names.
Allowed, that is the only prompt; denied, it leaves the credential where it was, and the next launch asks again.

Until the app has moved the credentials, the widget finds the data-protection Keychain empty, and it does not take that for a sign-out, which would forget the rows it last drew.
It asks the file-based Keychain whether it still holds anything, for the attributes alone, which that Keychain hands out without a prompt.
If it does, the widget draws its stale state instead, or its redacted placeholder where no feed was ever saved (every Mac updating from `1.1.0`, which had no widget).
The app asks WidgetKit to redraw as soon as it has moved anything, so the widget then finds the credentials where it looks.

A sign-out deletes from both Keychains, so that a credential the app has not moved yet cannot be moved on the next launch and sign the account straight back in.

The cost accepted is that the credentials no longer appear in the login keychain in Keychain Access.

## Why is App Transport Security disabled (arbitrary loads allowed)?

The macOS app's, the iOS app's and the widget extension's `Info.plist` all set `NSAllowsArbitraryLoads = true`.
Cirruscope connects to whatever Nextcloud server the user runs, and self-hosted instances are commonly reached over plain HTTP, or over TLS that falls short of what ATS requires.
ATS's default policy would refuse those connections outright, making the app unusable for a large part of its audience.
The setting does not make a self-signed certificate acceptable: allowing arbitrary loads relaxes ATS's own requirements but leaves the system's certificate trust evaluation in place, and nothing in the app overrides that evaluation, so a server whose certificate the system does not trust is refused with or without it.
The trade-off — giving up ATS's blanket transport guarantees — is accepted deliberately, because the destination is a server the user chose and controls.

## Why strict Swift 6 concurrency with no default main-actor isolation?

Every target builds with `SWIFT_STRICT_CONCURRENCY = complete` and `SWIFT_DEFAULT_ACTOR_ISOLATION = nonisolated`, so main-actor isolation is always explicit rather than assumed.
This is a correctness decision: Cirruscope lives among WebKit, AppKit, and authentication callbacks that do not all run on the main thread, and a closure the compiler inferred to be main-actor-isolated merely because of where it is written caused a real production crash when the framework invoked it off the main thread.
The codebase therefore standardizes on forming such closures in `nonisolated` factory methods that hop explicitly to the main actor.
See [AGENTS.md → Concurrency](./AGENTS.md#concurrency) for the pattern and the specific fix.

## Why does opening a new window not wait for the server?

Because a window is native UI, and native UI must never be gated on a network round-trip.
It used to be: ⌘N ran the same `presentInitialWindow(forLaunch:)` path as launch, which awaited `ServerConnection.validateAndPersist(_:)` — a live `capabilities()` fetch plus the theming assets `AccountStore.persist(theming:)` revalidates — and only then instantiated the window.
Measured against a healthy server on a fast connection, that was 1,035 ms of waiting for 33 ms of actual window creation, so the app looked frozen for a second every time.
The validation now runs behind the window instead of in front of it, and nothing about what gets refreshed changed.

The gate was never load-bearing for a user-initiated window, which is why removing it costs nothing: the session validated at launch, `NotificationMonitor` watches for revoked credentials throughout it, and `WebViewController+WKNavigationDelegate` catches a login redirect.
`openServerApp(_:)` — the View menu, the Dock menu, Spotlight, and Siri — and `WKUIDelegate`'s `createWebViewWith` had always opened windows with no validation at all, so ⌘N was the outlier rather than the rule.

Launch is the one case that still waits, deliberately.
There the validation result decides something a fast window cannot: whether the windows AppKit just restored may stay open at all, against a server whose credentials may have been revoked or whose version may have fallen below the supported minimum while the app was closed.
The trade-off accepted for every other case is that a window can briefly exist against a server the validation then rejects, which is resolved by closing web windows unconditionally on the unsupported-version path, as `requireSignIn()` already did for revoked credentials.
An unreachable server needs no such handling and in fact improves: the window opens instantly and surfaces its own retry UI, instead of the user staring at nothing until the request times out.

## Why do all web windows share one remembered size?

Because a window's size is a habit, not a property of what it shows.
A user settles on one comfortable size for Nextcloud in a window and expects the next window to match it, whether that window is opened by ⌘N, from the View or Dock menu, from Spotlight or Siri, or by the web interface's own `window.open()`.
`AppDelegate.presentWebViewWindow(targetURL:)` is where all of those converge, so applying one remembered size there covers every entry point at once, and none of them had to know the rule.

The size lives in `UserDefaults.standard`, through AppKit's own `NSWindow.saveFrame(usingName:)`/`setFrameUsingName(_:)` pair, rather than in the store beside the appearance settings.
Window geometry is this app's window chrome, not the connected account's data: it should survive a log out, and `AccountStore.disconnect()` deletes the account.
The appearance settings survive one too, but as a record in the store, because they are a choice the user made and the store is what migrates and is quarantined as a whole; a window size is a measurement AppKit takes again the moment it is lost.
And it is the standard defaults domain rather than the shared App Group suite because nothing but the app's own windows reads it: no extension has a window to size.
The framework pair carries the rest for free: it encodes the frame against the screen it was saved on and adjusts for a changed display configuration on the way back out.
`setFrameAutosaveName(_:)` would have been the shorter spelling but is unusable here, because it refuses a name another live window already claimed, so with several web windows open only the first would ever autosave.

Only the size is applied, never the position.
`AppDelegate.present(windowController:sender:)` already owns where a window goes, cascading each one off the last, and a remembered absolute position would compete with that — every window of a session would want the same spot.
A window's frame is still what gets stored, since that is what AppKit's mechanism speaks, and `WebWindowFrame.applySize(to:)` puts the origin back afterwards.
Fullscreen is excluded outright: a fullscreen window's frame is its screen's, so remembering it would open the next, ordinary window at screen size.

## Why does the app measure Nextcloud's header height instead of assuming one?

Because the bar Cirruscope uses as its title bar belongs to the server, and the server changes it.
A web window hides its own title bar and lets the web view reach the top edge, so the close, miniaturize, and zoom buttons are repositioned into Nextcloud's `#header` and vertically centered there.
That height used to be a constant in [`WebWindow`](./macOS/Web/WebWindow.swift), and it was Nextcloud server 34's: that release declares `$header-height: 50px`, server 35 declares `44px`, and the traffic lights consequently sat visibly low on 35 for everyone who upgraded their server without the app changing at all.

Keying a table off the server version would only move the assumption, since nothing guarantees the value is a function of the version: a theme may override the custom property the header's height is declared from, and a relative unit grows with the browser's own text size.
So the height is read where it is actually true.
[`HeaderHeight.js`](./macOS/Scripts/HeaderHeight.js) measures the header element's own bounding rect — what rendered, rather than a property that has to be parsed — once per document and again through a `ResizeObserver`, and reports it over a script message.
[`NextcloudHeaderHeight`](./macOS/Web/NextcloudHeaderHeight.swift) believes a reported height only within the range a real header falls in, so a header caught collapsed or mid-animation cannot place the buttons somewhere unreachable.

It is kept in `UserDefaults.standard` for the same three reasons the remembered window size above is: it is the app's own window chrome rather than the account's data, so it should survive a log out that deletes the account; nothing but the app's own windows reads it, so it has no business in the shared App Group suite; and one value serves every window, all of them showing the same server.
A height recorded against one server is simply corrected by the first page load against the next.

The trade-off accepted is a visible one, and the alternative was worse.
While no height has ever been reported the buttons are left exactly where AppKit puts them — no replacement at all — which costs a single shift on the very first window of a fresh install, once its first load reports; every launch after that reads the value back before the window is shown.
Shipping a fallback constant would remove that one shift by re-introducing precisely the thing that broke: a number that is right for one server release and quietly wrong for the next.

The horizontal half of the same bar goes the other way, and the asymmetry is the point.
How tall the bar is belongs to the server, so the page measures it and reports it; how far in the window buttons reach belongs to the app, so Swift computes it and the page is told.
[`WebWindow.windowButtonClearance(isFullScreen:buttonWidth:)`](./macOS/Web/WebWindow.swift) derives that distance from the very constants the buttons are laid out from — the last button's leading edge, the width of the button AppKit vends, and the gap the header keeps past it — and it arrives on `<html>` as `--cirruscope-window-button-clearance`, alongside the accent color and on the same publication schedule, which is the only thing the header's leading margin reads.
It used to read a hand-tuned `90px`: the same arithmetic written out a second time, in a file with no way of noticing when the first one changed, and no way of noticing native fullscreen either — where macOS moves the buttons into the auto-revealing title bar and the header needs no clearance at all, which is the excess inset issue #95 arrived as.
CSS cannot decide that for itself, `:fullscreen` being the Fullscreen API's pseudo-class about an element the page put in the top layer rather than anything about the window the page is in, so the `NSWindowDelegate` hooks that see each fullscreen transition state where the window is heading and the page is told per window — never broadcast, since a sibling window that is not in fullscreen would lose its own clearance.

One literal stays in the stylesheet, in a `:root` declaration, and has to: a `var()` reference to an unset custom property is invalid at computed-value time and would drop the margin outright, so a value must be in force from the first paint, before any Swift has run against the document.
What keeps it from going the way the old margin did is a test rather than a comment — [`WebWindowButtonClearanceTests`](./macOSTests/Windows/WebWindowButtonClearanceTests.swift) asks AppKit for a real window button through `NSWindow.standardWindowButton(_:for:)` and asserts that the function's answer for an ordinary window is exactly the number the stylesheet falls back to.

## Why are only parts of the app unit-tested?

The app splits into two halves, and only one of them repays unit testing.
The native half holds real decision logic that is pure input-to-output — whether two keyboard shortcuts mean the same keystroke, how one renders as symbolic text, how the store derives its snapshots — and that code is both cheap to test and demonstrably in need of it: the rule for comparing key equivalents was subtly wrong in a way that reading it never revealed.
The WebKit half is the opposite.
The code that talks to WebKit and to the page — navigation handling, downloads, injected JavaScript, and notification bridging — only means anything against a live Nextcloud server in a real web view, so a test there buys little beyond "the delegate fired" while costing a server fixture, network flakiness, and permanent maintenance.
Those paths are verified by hand against a real server, with the app's own `os` logging as the record.
What that code *decides* is pulled out of it wherever it can be, and is then native logic like any other.
Whether an address is the connected server's to display or the system's to open, whether it is one of the server's sign-in or sign-out routes, whether a navigation to the sign-out route is the user's, and what a web view does next while it works through a lapsed session are each answered by a value type that takes everything it needs as arguments, the time included, and the suites in [`Tests/WebView/`](./Tests/WebView/) cover all four against both app modules.

Tests are therefore expected wherever logic is Swift-only and server-free, including a decision a web view acts on, and deliberately absent around the code that hands those decisions to WebKit — a deliberate scope, not a backlog.
Two store methods sit on the hand-verified side of that line despite being persistence code: the sign-out, `disconnect()`, empties the real caches, the widget's saved feed, the record of notifications already seen and the real Keychain, withdraws the real delivered notifications and makes the real widget redraw, and `persist(theming:)` downloads over the network on every call, so both are verified by hand while the storage half of the first, `deleteAccount()`, is covered like everything else.

One habit comes out of the same work and generalizes: where the app depends on undocumented framework behaviour, the test measures the framework rather than restating the belief, so [`KeyEquivalentMatchingOracleTests`](./macOSTests/KeyboardShortcuts/KeyEquivalentMatchingOracleTests.swift) asks a real `NSMenu` what it matches and holds [`ShortcutMatching`](./macOS/ShortcutMatching.swift) to that answer.
The same shape reaches into WebKit where no server is needed: [`SafariUserAgentProbe`](./iOSTests/WebView/SafariUserAgentProbe.swift) loads `about:blank` into a real `WebPage` so that [`SafariUserAgentTests`](./iOSTests/WebView/SafariUserAgentTests.swift) can assert against the user agent WebKit actually reports.
[`ScriptNavigationSupersessionProbe`](./Tests/WebView/ScriptNavigationSupersessionProbe.swift) likewise drives a real `WKWebView` so that [`ScriptNavigationSupersessionTests`](./Tests/WebView/ScriptNavigationSupersessionTests.swift) can assert that a page's own script navigation supersedes a load the app started, which is why a web view no longer decides on its own that an app password was refused.
[`NavigationTypeProbe`](./Tests/WebView/NavigationTypeProbe.swift) does the same for [`SignOutNavigationTypeTests`](./Tests/WebView/SignOutNavigationTypeTests.swift), which asserts the navigation type WebKit reports for each way of reaching the sign-out route, the one fact that tells Nextcloud's own "Log out" from the page's own script.
See [AGENTS.md → Testing](./AGENTS.md#testing) for the rules and [Documentation/Testing.md](./Documentation/Testing.md) for the mechanics.

## Why does a Swift project carry a JavaScript linter?

Because the part of the app that has no tests is also where the code that is not Swift lives.
The entry above records that the code talking to WebKit and to the page — navigation handling, downloads, injected scripts, and notification bridging — is deliberately left out of the test suites, since it only means anything against a live Nextcloud server in a real web view, and of all of that, the injected scripts are the part the Swift compiler never sees either.
Sixteen files and just over a thousand lines, fourteen of them injected straight into the web pages' DOM: the sidebar toggle both apps click and the state it reports back, the header the Mac measures to place its traffic lights, the window drag, the page language, the local storage retention, the find match count, the ⌃⌘S the page must not swallow, the ⌘K and ⌘F offered to the page while a text field has focus, the `Notification` API override, the appearance attributes, the iOS app's safe-area insets and its notifications panel — with the remaining two behind the website's own progressive enhancements.
Nothing checked any of them.
A mistake in one is not a build failure but a feature that quietly does nothing against a server, which is exactly what hand-verification is worst at noticing, so static analysis — the only automated check that code can have — is now applied to it.

Biome is what applies it: one binary installed with `brew install biome`, one `biome.jsonc` at the repository root, and formatting and linting in the same pass.
That shape matters more here than any individual rule.
`Cirruscope/`, `Core/`, `macOS/`, `iOS/`, and `Widgets/` are synchronized folders, so anything dropped inside one of them is copied into the built app with no project-file edit and nothing to review — which turns "installs no folder next to the code" from a preference into a requirement.
The configuration is `biome.jsonc` rather than `biome.json` because JSONC accepts the same inline SPDX header every other source file here carries, where pure JSON has to be annotated in [`REUSE.toml`](./REUSE.toml) instead; `reuse` draws that same line itself, treating `.jsonc` as commentable and `.json` as not.
Its `files.includes` is an allowlist pinned to `*.js`, because Biome formats stylesheets and JSON by default and would otherwise rewrite the Xcode-owned files that `REUSE.toml` annotates precisely because they must never be hand-edited.

Adopting it forced one change in the app itself.
[`AppearanceAttributes.js`](./macOS/Scripts/AppearanceAttributes.js) and [`SafeAreaInsets.js`](./iOS/Scripts/SafeAreaInsets.js) were not programs at all but bare function expressions, which Swift completed by appending its arguments to their text — and no formatter can leave that alone, because terminating the expression with a semicolon detaches the call and the script then does nothing at all, silently.
Both now assign onto a `window.Cirruscope` namespace that Swift calls by name, which is a valid program either way, survives being re-evaluated in a page that already has one, and persists whether or not WebKit wraps the text in a function body of its own.
[`NotificationBridge.js`](./macOS/Scripts/NotificationBridge.js) hangs its activation hook on the same object rather than on a prefixed global of its own.
What did *not* move is how the scripts talk to each other: the selector [`NotificationsPanelState.js`](./iOS/Scripts/NotificationsPanelState.js) publishes for [`NotificationsPanel.js`](./iOS/Scripts/NotificationsPanel.js), and the appearance attributes the stylesheets read, stay on `<html>`, because a global is visible only in the content world that defined it and that is not a thing to depend on.
The namespace carries what Swift calls; the DOM carries what scripts tell each other.

ESLint with Prettier was the obvious alternative and lost on the synchronized folders.
Both arrive through npm, which means a `node_modules` tree of thousands of files somewhere in the checkout, kept out of the shipping bundle only by a project-file exception that a later reorganization can quietly undo — and it would put the first package manifest and the first lockfile into a repository whose entire dependency graph is three Swift packages, each needing its own SPDX coverage, its own ignore rule, and its own step in CI.
That is an ecosystem's worth of paperwork for fewer than eight hundred lines of DOM manipulation.
Prettier with oxlint lost for a smaller reason: two tools, two configurations, two installations, and two CI steps to do what one binary does.
Doing nothing lost on the paragraph above.

The trade-off accepted is that a checked script is not a verified one.
Biome can prove that the syntax parses, that the style is uniform, and that no name is used before it is declared; it cannot know whether `.app-navigation-toggle` is still the selector Nextcloud ships, which is the failure these scripts actually suffer.
Their behaviour stays verified by hand against a real server, exactly as before, with the linter as a floor under that rather than a replacement for it.
Biome's rule set is also narrower and younger than ESLint's, and its plugins are GritQL patterns a project writes for itself, so a rule this project turns out to want may not exist ready-made — and one rule has to be switched off outright, because Biome reads every `.js` file as a module and would therefore delete the `"use strict"` that [`site.js`](./Website/js/site.js) depends on for being loaded as a classic script.

## Why does every sentence in the Markdown files start on its own line?

Because git compares lines, not sentences.
These files were written one paragraph per line, some of those lines several thousand characters long, so any edit appeared in a diff as a whole paragraph removed and re-added.
Reviewers had to find the changed words by eye, and `git blame` attributed a whole paragraph to whoever last touched a comma in it.
With one sentence per line, a change touches only the sentences it changes.

Markdown renders a single line break inside a paragraph as a space, so the rendered page does not change.
The reformat was checked by rendering every file it touched through pandoc before and after it and comparing the two.

Hard-wrapping at a fixed column was the obvious alternative and is worse.
Inserting one word reflows every following line to the end of the paragraph, which is the same noise in a different shape.
The documentation-comment rule under [AGENTS.md → Code Style](./AGENTS.md#code-style) rests on the same principle: a line breaks only where a sentence ends, never at a fixed column.

The rule applies to every Markdown file in the repository, and deliberately not to commit messages and pull request descriptions, which GitHub shows with their line breaks as written.
The cost accepted is that the raw files have ragged line lengths and rely on an editor's soft wrap.
See [AGENTS.md → Documentation Instructions](./AGENTS.md#documentation-instructions).

## Why does Cirruscope address the user informally in every language?

Because the app, the website and the App Store texts are one voice, and a reader who meets "du" on the website and in the release notes and then "Sie" in the app hears two.
They had drifted apart: the website and the App Store texts said "du" and "tu" from the start, while the app's own German and French strings said "Sie" and "vous", its Spanish strings said "tú", and one German screen mixed both, a subtitle reading "Dein Nextcloud-Erlebnis" beneath a label reading "Geben Sie Ihre Nextcloud-Serveradresse ein" (fixed in 1.2.1).
The informal address was kept rather than the formal one because it is what most of what Cirruscope publishes already used, and because it suits a personal tool someone installs for their own account.

German writes the pronoun in lowercase, as the website does.
A string that addresses nobody, a menu command or a stated fact, is left neutral rather than made personal.

## Why is the settings tab for the server apps' keyboard shortcuts called "Keyboard Shortcuts"?

Because that is what it holds, and what macOS calls it.
Until 1.2.1 it was "Speed Dials" ("Kurzwahlen", "Numéros abrégés", "Marcaciones rápidas"), a metaphor nothing else in the app or on macOS uses, above a column headed "Shortcut" ("Tastenkürzel"), and beside App Store texts saying "keyboard shortcuts" ("Tastaturkurzbefehle") ([#141](https://github.com/i2h3/cirruscope/issues/141)).
Three names for one thing read as three things.

The names now follow Apple's own, measured in the strings macOS ships for its Keyboard and Desktop & Dock settings: "Keyboard Shortcuts" and "Keyboard Shortcut", "Tastaturkurzbefehle" and "Tastaturkurzbefehl", "Raccourcis clavier" and "Raccourci clavier", "Atajos de teclado" and "Atajo de teclado", the same in Latin American Spanish.
In every text a user reads, the app, the website and the App Store, the compound is used every time and the short form never, because Apple uses the bare "Shortcut", "Kurzbefehl", "Raccourci" and "Atajo" for a shortcut in the Shortcuts app, and Cirruscope offers actions there as well; inside the Shortcuts app Apple tells the two apart the same way.

## Why are the App Store texts kept in the repository, one folder per version?

Because App Store Connect shows them to no one but whoever is signed in to it.
The description, the keywords and the release notes are what users read about the app, yet git cannot compare two versions of them, a review cannot see a change to them, and an agent drafting the next release cannot read what the last one said.
Kept in [`AppStore/`](./AppStore/) as plain text, they are diffed, reviewed and translated like the website is.

The layout follows App Store Connect's own model rather than inventing one.
The description, the keywords and "What's New" are fields of each version there, so each version has a folder, and a folder for a version not yet submitted is simply its draft — written while the changes it describes land, rather than reconstructed from the git log on release day.
Languages are App Store Connect's own names for its localizations, not locale codes, so that a file maps onto a field without anyone translating `es` into whichever Spanish App Store Connect means.
Files are named after the fields they are pasted into, for the same reason.
A version's folder holds one subfolder per platform, because App Store Connect reviews each platform separately: the macOS and iOS builds of one build number cannot share a submission, and each is handed in with its own "What to Test".
The `iOS/` subfolder holds the TestFlight texts alone until an iOS release is planned, since the iOS app has no App Store listing.

The texts address the reader informally in every language, as the website and the app do, so the public story keeps one voice wherever it is told.
English is the source of truth and every other language is translated from it, as with the app's String Catalogs.

The folder is referenced by the Xcode project's main group for browsing and listed by no target, so nothing in it ships in a product, and `REUSE.toml` annotates it as a whole because a header written into a file would be pasted into App Store Connect along with the text.

The costs accepted are that a text unchanged from one version to the next is copied into the new folder rather than shared, so comparing two versions means `git diff --no-index` across two folders rather than one file's history, and that the folder is synchronized with App Store Connect by hand.
Nothing here uploads it — no `fastlane`, no App Store Connect API key — because either would mean a credential in or beside the repository for a task done a few times a year.
See [AGENTS.md → Repository Structure](./AGENTS.md#repository-structure) and [AGENTS.md → Localization Instructions](./AGENTS.md#localization-instructions).

## Why does the account store take its SwiftData container instead of reaching for the app's?

Because otherwise its logic cannot be exercised without writing to the developer's own account.
[`AccountStore`](./Cirruscope/Persistence/AccountStore.swift) keeps its `shared` instance — more than eighty call sites across both apps reach it that way — but the container arrives as an initializer parameter, so a test hands in an in-memory one and drives the shortcut and app-list rules against a store nothing else can see.
The same initializer takes the two things the store reaches outside itself for, the reserved-shortcut lookup and the change announcement, as plain closures.
The announcement defaults to the production post, and the lookup to reserving nothing, which is the true answer on iOS, where no server app is given a shortcut.
The Mac passes its menu-bar lookup explicitly when it builds `shared` in [`AccountStore+Shared.swift`](./macOS/Persistence/AccountStore+Shared.swift), so the Mac's shared store never answers with the default.

Closures rather than protocols and mock types, deliberately: the app has no dependency-injection layer and does not want one, and a protocol per collaborator would buy nothing over a function value here.
Those two are injected at all — rather than simply called — because the test bundle is hosted by the app, so the real menu bar and the real application delegate are both live during a test run: the reserved-shortcut lookup would answer from the storyboard's own shortcuts, and a test write would rebuild the app's actual View menu behind the test's back.
The same reasoning is why the app-list write takes the app's own `ServerAppTransferObject` rather than the network library's model, which neither test target links.
See [AGENTS.md → Testing](./AGENTS.md#testing) for the rules and [Documentation/Testing.md → Testing the account store](./Documentation/Testing.md#testing-the-account-store) for the mechanics.

## Why is a keyboard shortcut another app already uses rejected rather than moved?

Recording a combination that a different Nextcloud server app — or one of Cirruscope's own menu items — already holds is refused, naming the occupant, instead of quietly transferring it.
Two enabled menu items sharing one key equivalent have no reliable, documented tie-break in AppKit, so accepting the second assignment would leave one of the two unreachable and give the user no way to tell which.
Refusing in place keeps the menu bar unambiguous and puts the explanation where the user is already looking.
Transferring was considered and rejected: a shortcut silently disappearing from another app's row is a worse surprise than a keystroke that visibly declines to take.

Stored shortcuts can still collide — ones recorded before that check existed, and ones recorded for an app that returns to a server offering another app the same combination was recorded for meanwhile — and those are honoured for the first app in menu order while showing as unassigned for the other, rather than being deleted.
A duplicate is something the user once entered deliberately, so the app declines to destroy it behind their back and merely stops applying it; clearing or re-recording the winner hands the combination back.
See [`AccountStore.shortcut(forAppID:)`](./macOS/Persistence/AccountStore+KeyboardShortcuts.swift).

## Why can Siri not open a specific Nextcloud app by name, when Spotlight and Shortcuts can?

Because macOS 26 refuses the phrase, not because the app fails to offer it.
[`ServerAppShortcuts`](./Cirruscope/AppIntents/ServerAppShortcuts.swift) declares both a parameter-free phrase and two that interpolate the app parameter, and the system accepts only the first: `linkd` logs `Skipping phrase template with an unrecognized token: Open ${target} in ${applicationName}` for each parameterized template and then `Empty spans, will not donate`, so Siri receives no phrase carrying an app name and falls back to merely launching Cirruscope.
Everything the phrase would need is in place and verified in the built metadata — `OpenIntent` conformance (which is what records the `com.apple.link.systemProtocol.OpenEntity` system protocol), a `numericFormat` on the entity's `TypeDisplayRepresentation`, and a `name` property bound to Spotlight's `displayName` — each matching Apple's "Adopting App Intents to support system experiences" sample field for field.

That this is a platform limitation rather than an app defect was established by building that sample and installing it unmodified: it is rejected with the identical message, in both `de-DE` and `en-US`, on a freshly booted system.
Chasing it in app code cost considerable effort, so the reproduction is worth remembering — when a spoken phrase silently does nothing, register Apple's sample and compare before changing anything here.

**On iOS this does not happen, which was measured rather than assumed.**
The iOS app was built, installed on a simulator and launched, and `linkd` processed all three templates without complaint: the log shows `Interpolating Öffne ${applicationName} ${target} with Cirruscope` and `Interpolating Öffne ${target} in ${applicationName} with Cirruscope`, and neither "Skipping phrase template with an unrecognized token" nor "Empty spans, will not donate" appears anywhere in it.
The macOS symptom is simply absent.

What that does *not* yet establish is that iOS donates a working parameterized phrase, and the same log says why: it ends with "Generated 1 AppShortcuts with 1 total phrases".
Three templates went in and one phrase came out, which is what should happen when `${target}` has no values to interpolate — the app under test had no account, so the entity query returned nothing.
So the finding is narrower than it looks and worth stating exactly: the token is recognized on iOS where it is not on macOS, and whether the phrases then reach Siri with real values is still open.
Finishing it needs an account on a real server, and a device rather than a simulator.

The parameterized phrases stay in the source regardless.
They cost nothing, they are what the API documents, and they begin working the day the system stops rejecting them.
Nothing about this affects Spotlight, which indexes each app as a [`ServerAppEntity`](./Cirruscope/AppEntities/ServerAppEntity.swift) and works, or the Shortcuts app, which offers the app parameter and works; only spoken phrases are constrained.

So the integration ships, but unannounced: the website gives Spotlight and the Shortcuts app a feature each and never names Siri ([`Website/index.html`](./Website/index.html) and its `de`/`fr`/`es` counterparts).
Promising a spoken phrase that the system currently discards would be a broken promise, while shipping it quietly costs nothing and means the feature simply starts working if a later macOS release accepts the phrases.
Do not add Siri to that copy — or to any other user-facing text — without first confirming that a spoken phrase really does open an app.

## Why do the App Intents strings name Nextcloud in some places and not others?

Because the two product names are easy to confuse, and each surface differs in how much context it already gives.
What the user opens is a *Nextcloud* app — Files, Notes, Talk — presented *by* Cirruscope, so neither name alone is right everywhere.
The rule the strings follow: name the server product only where nothing else identifies what the entry is, and never call these "Cirruscope apps", which would be plainly wrong since the apps belong to the server.

Named, because the surface has no other context: the entity's type name and its numeric form (`Nextcloud Server App`, the kind of value the Shortcuts app shows for the parameter), the Spotlight subtitle, the Spotlight keywords, and the action's title and description, which are also how someone searching the Shortcuts action list for "Nextcloud" finds it at all.

The subtitles follow one pattern, *`<what it is>` in Nextcloud `<the app it lives in>`* — "Note in Nextcloud Notes", "Conversation in Nextcloud Talk", "Collective in Nextcloud Collectives", "Page in Nextcloud Collectives".
Naming the app alone was tried first and read badly on a live account: a row titled with a colleague's name under "Nextcloud Talk" says where the thing came from and leaves what it is to be guessed, Talk holding calls and messages as well as conversations.
Both halves are therefore said outright, and said the same way everywhere, so a column of mixed results reads as one list rather than four.

A page pays for that pattern, and knowingly.
The name of the collective it belongs to would be the better answer to "which of my two pages called Notes is this" — but that is the rarer question, and one row reading "Nextcloud Handbook" among three reading "… in Nextcloud …" reads as a different kind of entry altogether.
Which collective a page is in is still carried, by the artwork — that collective's own emoji — and by the keywords.

The server app is the one entity outside the pattern, because it has no app to be *in*: its subtitle stays `Nextcloud`, the title already being an app's name.

Left out, because the context carries it: the intent's parameter is simply `App` with "Which app?" as its prompt, and the parameter-free Siri phrase says "Open an app in Cirruscope".
Every phrase must interpolate the application name, so naming the server product there too would put both products in one spoken sentence and imply they are the same thing.
A bare "app" is likewise not among the entity type's `synonyms`: too generic to match on without pulling in unrelated utterances.
See [`ServerAppEntity`](./Cirruscope/AppEntities/ServerAppEntity.swift) and [`ServerAppShortcuts`](./Cirruscope/AppIntents/ServerAppShortcuts.swift).

## Why are the App Intents type names in title case when their counts are not?

Because the Shortcuts app shows a type name as a name, and Apple's own types are cased that way: "Checklist Item" counted as "%lld checklist items", "Smart Mailbox" opened by "Open Smart Mailbox".
Anything the Shortcuts app shows as a name is therefore in title case: the action titles, the App Shortcut tile, the parameter titles and the five entity type names, "Nextcloud Server App", "Nextcloud Note", "Nextcloud Talk Conversation", "Nextcloud Collective" and "Nextcloud Collective Page".
Descriptions, prompts, Spotlight subtitles, spoken phrases and the numeric forms are sentences, and are in sentence case.

The type names are where it matters most, and where 1.2.0 got it wrong ([#136](https://github.com/i2h3/cirruscope/issues/136)).
Each query lets the Shortcuts app enumerate its entities, so it generates a Find action for each type and titles it with the type name, beside actions titled in title case; and in sentence case, "Nextcloud note" and "Nextcloud collective" read as the apps Nextcloud Notes and Nextcloud Collectives with their names miswritten.

German capitalizes nouns regardless.
French and Spanish type names start with a capital and are otherwise in sentence case, product names keeping theirs, as Apple's own are ("Boîte aux lettres intelligente", "Buzón inteligente").
Synonyms are matched against what someone says rather than shown, so they stay lowercase.

## Why can the Shortcuts actions appear in English on a Mac set to another language, when every catalog translates them?

Because the Shortcuts app does not read an app's strings when it lists actions: it reads an index of its own, which the system builds for a set of languages, and asks it for English when the current language is not among them.
That is what [#137](https://github.com/i2h3/cirruscope/issues/137) turned out to be, measured rather than assumed.
On 2026-10-05 the Mac's index held `["nl", "fr", "hu", "de", "en"]`, and with the system set to `es-DE` the Shortcuts app queried it for `locale: en`, for Apple's own actions as much as for Cirruscope's, while in `fr-DE` it queried `locale: fr` and showed French.
The bundle was never the problem: the shipped `es.lproj` translated every one of the names, and Apple's own resolver, `LNStaticDeferredLocalizedString`, answered Cirruscope's Spanish for `es`, `es_ES`, `es_DE`, `es_419`, `es_MX` and `es_US`.
Spanish entered the index only after a restart and a full re-index.

So when an action shows in the wrong language, check what the Shortcuts app asked for before touching a catalog.
`/usr/bin/log show --last 10m --style compact --predicate 'process == "Shortcuts" AND category == "ToolKitDatabase"'` shows the `locale:` it queried, and `--predicate 'subsystem == "com.apple.shortcuts" AND eventMessage CONTAINS "indexLocaleIds"'` shows which languages the index holds.
[`ShortcutsNameTests`](./Tests/AppIntents/ShortcutsNameTests.swift) covers the half the app answers for, that every action title and type name is translated in every shipped localization.
Neither an `es-419` localization nor renamed keys would change any of this, and nothing the app can call asks the system to index another language.

## Why are the server apps listed alphabetically instead of in the server's own order?

The server reports a position for each app, the one arranging the web interface's app menu, and Cirruscope ignores it for ordering and sorts by localized name instead.
That order is a layout: an admin arranges it, and it works in a browser window because the menu it belongs to is right there, spatial and small.
A native menu is not read that way.
Nobody scans the View menu, the Dock menu, or the iOS app's title menu for the third item — they scan it for a name, and an order with no visible logic makes that a linear search every time.
Alphabetical is the only ordering a user can predict without having seen the list before, which is why the standard macOS lists that grow with the user's own data are sorted that way too.

One rule serves every surface on both platforms.
The comparison itself is [`sortedByName()`](./Core/ServerApps/ServerAppTransferObject+Sorting.swift), shared so the two apps cannot drift, and it is applied at the one read every surface on both platforms shares — [`AccountStore.serverApps`](./Cirruscope/Persistence/AccountStore.swift) — rather than in each of them: the View menu, the Dock menu, the Keyboard Shortcuts settings tab, the Shortcuts and Siri lists, the Spotlight index, the iOS app's title menu, and the iPad's View menu therefore cannot disagree about where an app sits — which matters most in that settings tab, where the row a user assigns a shortcut to should be findable in the same place as the menu item it drives.
That the App Intents surfaces list the apps this way without knowing the rule exists is the argument for where it sits: they read the same snapshot every other surface does.
It also keeps the duplicate-shortcut rule above honest, since "the first app in menu order" now names the first app the user actually sees.
The collation is `localizedStandardCompare(_:)`, the one Finder sorts names with, rather than `<`, which would file a lowercase name behind every uppercase one and read "Talk 10" as preceding "Talk 2".

The server's position is still recorded on every refresh rather than discarded, so offering it back — as a preference, say — needs no schema change.

## Why does a page arriving in another language refresh the app list, rather than a timer or the app coming forward?

Because a page is the one thing that knows the language the server names the apps in, and a language change produces exactly one.
Nextcloud translates the names in its navigation into the account's language, and changing that language in its personal settings saves it and reloads the page, nothing more, so the app list both apps persist kept the previous language's names until the next launch ([#138](https://github.com/i2h3/cirruscope/issues/138)).

The server writes `<html lang>` from the same lookup that translates those names, so once a page has finished loading both web views ask it, through [`PageLanguage.js`](./Cirruscope/Scripts/PageLanguage.js), and [`PageLanguage`](./Cirruscope/PageLanguage.swift) decides whether that is a change.
Every finished page is asked, but only one the server marks as a signed-in user's answers: the sign-in form has no user session and is in the browser's language, and a public share's layout never carries the mark.
The first language seen is a baseline, on the assumption that the session which loaded the first page fetched the list as it started, and one record serves every window, so two windows reloading together refresh once.
The same check also notices a language changed on another device, at the next full page load after that baseline.
A report that is stale costs a redundant fetch or two, a page restored from the back-forward cache counting once as it arrives and again as the next fresh page does, but their names are the server's own and their writes are admitted like any refresh's.

Refreshing whenever the app comes forward was rejected, because it misses the reported case outright: the language is changed inside the app, which never stops being active.
Refreshing on every finished page, or on a timer, was rejected because each refresh also asks the server about every app's icon, and a rate limit tight enough to matter would usually swallow the very reload that carries the new language.
Watching the settings page's own request was rejected as the most fragile of all, tying the app to one form's network traffic.

## Why are Talk conversations listed by activity when the server apps are listed alphabetically?

Because the two lists answer different questions.

A list of server apps is a menu of fixed things.
Nobody scans it for the third item; they scan it for a name, which is why it is sorted the way Finder sorts names and why an order the server chose is ignored.
A list of conversations is a record of what has been happening, and the question asked of it is "what is new" — so it is ordered most recently active first, which is also how Nextcloud's own Talk interface presents it and what the network library's documentation says the server expects of a client, the server not sorting them at all.

The ordering is total rather than merely by timestamp, and that part is not cosmetic: the server stamps activity in whole seconds, so ties are ordinary rather than theoretical, and `sorted(by:)` promises no stability.
Two conversations sharing a second would otherwise be free to swap places between one list and the next, which for a donated Spotlight item means the identifier behind a row changing under the user.
Name settles a tie and the token settles that.

Notes follow the same reasoning to a third answer: favourites first, then most recently changed.
A favourite is the only thing in that data which is the user saying "this one matters", so it is what a list offering a handful should offer first, and Nextcloud's own Notes interface orders them the same way — a list that disagrees with the app it mirrors reads as a bug rather than as a choice.
Every one of these orderings is made total by falling through to a name and then to an identifier, for the reason above: an unstable order moves the identifier behind a donated Spotlight row under the user between one refresh and the next.

So the rule is not "sort alphabetically" or "sort by recency" but: sort by what the list is *for*, decide it once at the single read every surface shares, and make it total.

## Why is a conversation's unread count not stored?

Because it would be a number the app is confidently wrong about.

The server reports how many messages are unread in each conversation and whether any of them mentions the account, and both are tempting: an unread count is exactly the sort of thing a Spotlight result could carry.
But what reads this is an index refreshed when the *conversation list* changes — at launch, at sign-in, on a refresh — and not when a message arrives or is read.
A stored count would therefore be correct at the moment it was written and drift from then on, with nothing on the result to say how old it is.

A count that is only sometimes right is worse than no count at all, because the user cannot tell which time it is.

## Why is a collective addressed by `<slug>-<id>` rather than by its name?

Because that is what the app that owns the route matches first, and building the other form is what made both collectives and their pages open the wrong thing on a real server.

This was for a long time the one address in the app not read out of the owning app's own routing.
Talk's conversation route came from the controller declaring it and the Notes route from that app's `routes.php`; the Collectives app was installed on none of the instances available at the time, so its addresses were derived from a production URL captured in the wild plus what the network library documents about the fields.
That produced a bare slug for the collective and, for the page, the whole ancestor chain of titles with a `fileId` query item as a hedge.

Both were wrong, and they failed in the way an unverified route does: on a live account every selection resolved, every window opened, and none of them showed what had been asked for — which is indistinguishable from the feature working until somebody looks at the window.

The routing was there to be read the whole time; it is simply not where the other apps keep theirs.
Collectives declares a catch-all on the server (`/{path}` → `start#indexPath`) and decides everything in its Vue router, and `src/router.js` declares, in order:

    { path: '/:collectiveSlug-:collectiveId(\\d+)', children: [
        { path: ':pageSlug-:pageId(\\d+)' },
        { path: ':page(.*)' } ] },
    { path: '/:collective', children: [ …the same two… ] },

So each half has a canonical form and a fallback, and the app now builds the canonical one wherever it can: `<slug>-<id>` for the collective and for the page.
Both halves come from the server, neither can be ambiguous, and it is the form the app's own links carry.

The fallbacks are kept because they are the documented reality of an older server, not a guess: the library states that a collective's `slug` is `nil` on an instance whose Collectives app predates slugs.
Such a collective is addressed by its name, and such a page by its ancestor path — which is the one branch that can still be wrong, and the only one that still carries `fileId`, that being the part the server can resolve a page from when the path is not what it expects.

When no address for a page can be built at all, the intent opens the **collective** containing it.
That is certainly the right neighbourhood, and a person who asked for a page and was shown its collective can see both what happened and where to go next; opening nothing would read as the app having failed, and opening something arbitrary would be worse.

The lesson worth keeping is not about collectives.
A route nobody could verify was documented as unverified, hedged, and shipped — and the hedge did not save it, because "opens a window on the right server" looks exactly like success.
What settled it was reading the owning app's routing, which was public the whole time.

## Why are collectives gated before they are asked for, when Talk and Notes are not?

Because the gate saves a different number of requests.

Talk and Notes each advertise a capability, and the app still decides from the response: acting on the capability would save one request, at the cost of either fetching the capabilities separately or threading them through callers that do not all have them.
Collectives advertises no capability at all, and the server lists pages *per collective* — so a refresh is one request for the collectives plus one for every one of them.
On an instance without the app, all of those are wasted rather than one.

The gate is also free here in a way it is not elsewhere.
The network library's own documentation points at the navigation entry with the identifier `collectives`, and that list is something this app already fetches and stores a moment earlier, so the check is a read of local data rather than a round trip.

A `404` is still handled, because the gate is a prediction made from a list that can be one refresh out of date.
Either one clears what was stored, since both say the app is gone: the gate before anything is asked, and a `404` when the stored list is a refresh behind.
Only a failure of any other kind keeps the previous list, for the reason given for Talk below.

## Why is a note's text neither stored nor indexed?

Because the store is an unencrypted file in a container shared with an app extension, and a person's notes are the most private thing this app has any reason to touch.

Apart from the single-note widget below, the app never downloads the text either: it asks the server for summaries of the notes, which leave the content of every note out.
They are mapped into this app's own value type, and `NoteTransferObject` has no field for a body, so nothing downstream can be made to carry one by accident, and a test asserts that shape rather than a behaviour precisely so it fails the day somebody adds one.

The obvious middle ground is to leave the body out of the store but hand it to Spotlight as `textContent`, so a note could be found by a phrase inside it.
**That is not a privacy win and is declined for saying so.**
Spotlight's index is itself a file on disk, no more encrypted than the store, and putting the text there moves the exposure rather than removing it — while making it harder to see, since nothing in this app's own code would then contain the note.
Full-text search over notes is a feature worth having, and if it is built it should be built deliberately, with its own entry here saying what it costs.

What is kept is a title and a category, which is enough to find a note and open it.
The body is fetched by the web view from the server at the moment the note is actually opened, over a connection that was going to carry it anyway.
The single-note widget is the one surface that draws a note's beginning: it fetches the one configured note on each refresh, cuts the text to a fixed length, and renders the start of it verbatim.
Cirruscope itself saves only that note's summary (title, category, flags and dates), never its text, to the App Group container, but the rendered card is kept by the system in WidgetKit's store outside the App Group, so the beginning of the note does sit on disk for as long as the card shows it.
After one failed refresh, a laptop offline for instance, the card drops the text and shows the stale state instead.

What remains is that every refresh lists every note rather than only those that changed, because the store keeps no record of when it last asked; the listing carries no text, so that costs a list of titles rather than the account's notes.

## Why is Talk's availability decided from a 404 rather than from the capability the server advertises?

Because the capability is a prediction and the response is the answer, and this project has already made that call once.

Talk does advertise a `spreed` capability, so gating on it is possible — but acting on it means either an extra request for the capabilities, or threading a `CapabilitySet` through every caller of the refresh.
The three callers differ: the Mac's application delegate has just validated the server and holds them, while the Mac's sign-in screen kept none from its own validation and the iOS app's `Store` has none to hand.
A server without the app answers `404` regardless, which the network library surfaces as a not-found error, so the response settles the question for every caller with no extra round trip and no parameter.

The cost accepted is one wasted request per refresh against an instance that will never have Talk.
That is the same bargain already recorded for how iOS decides its notifications app is missing, and it buys the same thing: one code path rather than two, and no second source of truth to fall out of step.

Only a `404` clears what was stored.
Every other failure leaves the previous list alone, because an unreachable server has told us nothing — emptying a Spotlight index because a laptop woke up on a captive portal would be reading silence as an answer.

## Why does Cirruscope assume HTTPS for a server address entered without one, and say so out loud?

Because the alternative is guessing on the user's behalf and never telling them.
An address needs a scheme before anything can be requested, and HTTPS is the only defensible default: it is what a public Nextcloud serves, and silently falling back to HTTP on failure would downgrade a connection the user believes is encrypted.
So a bare `localhost` or `cloud.example.com` becomes `https://…`, and HTTP is reachable only by typing `http://` explicitly — never inferred, not even from a port that suggests it, because port 8080 is as common for plain HTTP as it is for TLS behind a proxy and a rule that is right half the time is worse than one the user controls.

The assumption is also made visible.
Made silently inside the sign-in action, it would leave someone who typed `localhost` against a server with no certificate looking at "Could Not Reach Server", with no way to learn that HTTPS had been chosen for them.
[`ServerAddressFormatter`](./macOS/ServerAddress/ServerAddressFormatter.swift) rewrites the field to the address the app resolved the moment editing ends — tabbing out, clicking elsewhere, or pressing Return — and a hint under the field names the assumption whenever Cirruscope supplied the scheme.
A formatter rather than a delegate callback because AppKit runs it from `NSControl.validateEditing()`, before the field's delegate is notified and before its action is sent, which is the only hook where the rewrite lands ahead of everything that observes it.

That is also why the field's action does not fire on losing focus, only on Return.
Were it to click the Connect button whenever editing ended, tabbing out of the field would start a whole network sign-in — before the user had any chance to read what the address had become, and, since that window has no key view loop, without focus even leaving the field.

The same normalization refuses what it cannot use, rather than passing it on.
A scheme Cirruscope cannot speak is named in the error instead of having `https://` pasted in front of it (which would turn `ftp://x` into `https://ftp://x/` and treat a `javascript:` input as the beginning of a host name), and credentials in an address are refused rather than dropped, both because the app password comes from Login Flow v2 a step later and because `https://cloud.example.com@evil.example` reads as one server while naming another.

## Why is a pasted Nextcloud link reduced to the server address?

Because that is what people paste.
Asked for their server, users copy the URL out of the browser they are signed in to — `https://cloud.example.com/index.php/apps/files?dir=/&fileid=12`, a `/s/…` share link, a Talk `/call/…` link — and every one of those is the right server with the wrong path.
[`ServerAddress`](./Cirruscope/ServerAddress/ServerAddress.swift) therefore cuts the path at the first segment that belongs to Nextcloud's own routing and keeps everything before it, so a subpath install keeps its subpath (`nextcloud` is deliberately not one of those segments) while a deep link collapses to the instance root.

Dropping the query and the fragment is not a nicety but a correctness fix: `Rainmaker.Server` derives every endpoint by appending a path to the address it is given, which leaves a query in place, so an address carrying `?dir=/x` would have sent it along with every OCS request and with the Login Flow v2 POST.
A trailing slash, by contrast, makes no difference to that appending, which is why the canonical form has none — matching the address the server itself reports back at the end of the login, which is what actually gets persisted.

The trade accepted is that an instance installed under a subpath literally named after one of Nextcloud's own entry points would be truncated wrongly.
That is worth it precisely because the result is written back into the field: the user sees the address the app arrived at and can correct it before anything is sent.

## Why does the server address have its own error type instead of cases on `CirruscopeError`?

[`CirruscopeError`](./Core/CirruscopeError.swift) collects the operational failures the app's facilities throw — a Keychain rejection, an unexpected HTTP status, a login that timed out.
The ways a typed address can be unusable are statements about one text field's contents, and there are nine of them, so folding them in would have made the shared error type mostly about the sign-in field.
Keeping [`ServerAddressError`](./Cirruscope/ServerAddress/ServerAddressError.swift) separate is also what lets the normalizer be `throws(ServerAddressError)`: the sign-in action then handles a closed set of input problems, instead of a signature that admits a `keychainFailure` it cannot produce there.

## Why does the iOS web view get its insets pushed in from SwiftUI rather than reading `env(safe-area-inset-*)`?

Because the page is covered by more than the device covers it with.
The iOS web view [ignores the container safe area](./iOS/Views/NextcloudView.swift) so Nextcloud's backgrounds and borders reach the bezel instead of stopping at a letterboxed rectangle, and the content inside them then has to be inset back off the notch, the home indicator, and the toolbar.
WebKit can account for the first two on its own — that is what `env(safe-area-inset-*)` reports — but it has no idea a native toolbar is floating above it.
Measured on an iPhone 17, the device inset is 59 points and the total obstruction 116; reading only what WebKit knows would leave the page half-inset.

So SwiftUI measures instead, and [`SafeAreaInsets.js`](./iOS/Scripts/SafeAreaInsets.js) publishes the result onto `<html>` as four custom properties the stylesheet references — the same shape the Mac already uses to hand its accent color to the page, for the same reason: CSS cannot ask the app a question, so the app has to answer before it is asked.
The values are re-published whenever the geometry changes and re-seeded into every document as it starts parsing, so a rotation, a different device, or a Display Zoom setting needs no new number anywhere.

The API that would have made all of this unnecessary is `WKWebView.obscuredContentInsets`, new in iOS 26 and exactly this feature: it shrinks the layout viewport and fixes up `position: fixed` elements itself, no stylesheet involved.
It is unreachable.
SwiftUI's `WebView`/`WebPage` pair exposes no inset property and no accessor to the `WKWebView` underneath it, so using it would mean dropping back to a `UIViewRepresentable` and giving up `WebPage`'s title, navigation stream, and JavaScript interface — a large loss to avoid four CSS declarations.
That trade is worth revisiting the moment WebKit surfaces the property on `WebPage`.

The accepted limitation is that the insets cross as points and are written as CSS pixels without conversion, which is only true while the page declares a viewport of `width=device-width` at scale 1.
Nextcloud does.
Deriving a scale factor instead was tried and is worse: at document start, when the seed runs, the viewport meta has not been applied yet and `clientWidth` still reports the 980-pixel default, so every page would open inset by roughly two and a half times before being corrected.

## Why does the iPhone's title bar name the Nextcloud app instead of the web page?

Because the page's own name is mostly the server's.
Nextcloud titles a document with the application followed by the instance, so the web view reports "Files - Nextcloud" where the useful word is the first one — and on an iPhone that title is not just a label but the button that opens the app menu, sitting between the app-navigation toggle and the account menu on a bar a few hundred points wide.
Everything the title does not spend is spent by those.

The short name was already on hand.
The [navigation endpoint](./Core/ServerApps/ServerAppTransferObject.swift) reports each app's display name, already localized by the server, and Cirruscope keeps it to label the menu items; the loaded URL says which of those apps is on screen.
So the title costs no request, no cache, and no string of ours to translate — the one thing Cirruscope has to supply is the [rule for reading a URL as an app](./Core/ServerApps/ServerAppTransferObject+Resolution.swift), and macOS needs that rule anyway, to decide whether a window is already open on a page.
That rule asks the app's own path first and its identifier only second, because the path is what the server actually serves the app at while the identifier merely usually matches it.

Not every page is reached under its app's own prefix, and Talk is why that matters.
An app may register a route at the server's own root instead — the mechanism is `root: ''` on its controller's `FrontpageRoute` attribute — and Talk does exactly that for `/call/<token>`, which is where an iPhone lands the instant a conversation is opened.
Such a path names its owner nowhere, so the title fell back to the page's own, and the result was both long and redundant: the navigation bar read "Ada - Talk" directly above Talk's own header already showing the conversation.
[A small table](./Core/ServerApps/ServerAppPath.swift) maps such a route to the path of the app that owns it, and the ordinary comparison does the rest.
It maps to the *path* rather than to the identifier on purpose, so an app named differently from the path it is served at needs no second rule.

That table is a short list and can be regenerated rather than guessed at: the routes that escape their app are the ones declaring `root: ''`, so grepping an installed instance for that attribute finds them.
On Nextcloud 34 with Talk installed it also finds `/settings/apps` and `/u/<userId>`, which are left out deliberately — the app-management and profile pages belong to no app the navigation endpoint offers, so there is no name to resolve them to.

The alternative was to stop reading URLs and read the page: Nextcloud's server-rendered layout puts the real identifier on the document as `<div id="content" class="app-spreed">`, and that marker survives the single-page route change which defeats the URL, because it is written once per document load.
It would need no table and never go stale, and it would be cheap: `SidebarToggleState.js` already observes `class` attributes across the whole document precisely to survive these navigations, and both platforms already have the handler its messages arrive on, so the marker would be one more field on a message that is already sent.
What it was rejected on is not cost but fit.
It answers only for a document that has loaded, while the Mac has to know which app a window will show *before* it loads it — that is the whole point of asking, since the alternative is opening a second window on a page the user already has open — so the URL rule is needed regardless and the DOM would be a second source of truth over the same question, with a precedence rule between them for every moment a document is still arriving.
One table of one entry, shared by both platforms and true offline, is less to keep honest than two mechanisms that must agree.

So the page title remains the answer for pages that genuinely belong to no app, which is a class and not a failure, and it is shortened rather than shown raw: [`PageTitle`](./Cirruscope/PageTitle.swift) drops the instance's name, which is what made the full title long to begin with.

That shortening is positional — it drops the last of the components Nextcloud joins a title from — rather than matching the instance's real name, which the theming capability carries but neither app stores, so the rule needs nothing but the title itself.
An instance whose own name contains " - " is therefore only partly shortened.
That is a longer title rather than a wrong one, which is the trade taken deliberately: the rule declines to apply at all wherever it would produce an empty string, because a title is something a user reads and no shortening is worth showing them nothing.

## Why does the iPad's View menu open an app in the window in front, rather than the window already showing it?

Because an iPad window is a scene Cirruscope does not track, and the one window it can name without tracking anything is the one the user is looking at.

On the Mac the View menu brings forward a window already showing the chosen app and opens one otherwise, which works because `AppDelegate` keeps every window controller it presents and each web window can work out from its own address which app it shows.
On an iPad each window is a SwiftUI scene with a `NextcloudView` and a `WebPage` of its own, and the menu bar is told nothing about them except which one is in front.
So the screen publishes its page as a focused scene value, [`ServerAppCommands`](./iOS/ServerAppCommands.swift) reads it back through `@FocusedValue`, and the chosen app loads there — which is also what that window's own title menu does.
SwiftUI keeps each scene's state to itself, so matching the Mac would need every scene to register its page in a process-wide list, leave it again when the scene disconnects, and be brought forward through UIKit's scene activation — a second registry of windows, kept true through every navigation, for a behaviour an iPad user has less reason to expect.

It is a *scene* value rather than a focused one because focus inside the web view belongs to WebKit's own first responder, which SwiftUI's focus system never sees, so a plain focused value would vanish the moment the user typed into a Nextcloud page.
It is the page rather than a closure because a closure is a new value on every redraw and every new value rebuilds the main menu, while a page keeps its identity for as long as its window lasts.
It is withheld until the window has measured its insets, for the reason the first load is: nothing may load into the page before the first document can inset itself.
While an account is connected but no window in front has a page, the items are disabled rather than removed, so they keep their place in the menu; signed out, there are none.
The same window also publishes its display scale, and that is not decoration: command content is laid out in no window, with SwiftUI's default scale of one, so the icons — bitmaps rendered at whatever scale their view is given — came out at a third or half the resolution of the screen showing them, and blurred.

[`EntityOpening`](./Cirruscope/AppIntents/EntityOpening.swift), the seam Spotlight and the Shortcuts app use, was deliberately not reused.
It serves a request with the window most recently brought to the front — see the next entry — and it keeps a request that arrives while no window can serve it until one can.
That suits a request from outside the app, which names no window.
It does not suit a menu, which always means the window in front and must never be held for later.

The items carry no keyboard shortcuts.
Every shortcut on the Mac is one its user recorded, into that Mac's own store, and deciding which app a keystroke reaches goes through AppKit; iOS has no recorder and a store of its own, so there is nothing to apply.
Numbering the apps ⌘1 to ⌘9 was considered and not done: the list is alphabetical and follows whatever the server offers, so a number would silently move to another app whenever one is installed or renamed, and each would be taken from the Nextcloud page underneath.
The cost is that an app cannot be reached from an iPad's keyboard; recording shortcuts on iOS is where that would be fixed, together with a reserved-shortcut lookup of its own.

## Why does a Spotlight result on an iPad open in the window most recently in front?

Because a request from outside the app names no window, and the window the user last brought forward is the best answer available without the app tracking its windows itself.
The window that appeared last is no answer, because it may since have been closed, and a result picked in Spotlight would then load into a web view nobody can see.

[`EntityOpening`](./Cirruscope/AppIntents/EntityOpening.swift) therefore holds one handler per window rather than one for the process.
Each iPad window installs its own when it starts, installs it again whenever its scene becomes active, which brings it to the front of the list, and removes it whenever its scene goes to the background, which hands requests to the window in front before it.
The view disappearing removes it too, but the background is the signal relied on, and that was observed rather than assumed: closing windows under Stage Manager sent their scenes to the background without `onDisappear` ever running, so an opener removed only on disappearance lingered and could keep serving a window nobody could see.
A request arriving while every window is in the background waits in the latch for the one that comes forward, which a Spotlight tap brings about by itself.
A sign-out discards a request still waiting there, since it was made for the account signing out and, on the same server, would otherwise open in the session of whoever signs in next.
macOS keeps a single handler for the whole process, installed at launch and never removed, because `AppDelegate` already decides which of its windows a request belongs in.

A window starts serving only once it has measured its insets, and a request waiting from a cold launch becomes that window's first document rather than a second load straight after the server's front page.
The window's other first-run work — refreshing the app list — is keyed to a flag of its own rather than to the page still having no address.
It used to be the latter, and a request served before the first measurement left the address set, so a cold launch from Spotlight opened the right thing and then never refreshed the app list for the whole session.

The limit accepted is that "most recently in front" means the window whose scene most recently became active.
With Stage Manager several windows are active at once, and moving between them changes which is key without changing any scene's phase, so a request can land in a window that is visible but not the one being typed into.
A Spotlight result is also delivered to one particular scene, which need not be the one serving it.
Knowing the key window would mean observing UIKit's key-window changes from every scene, for a case — several windows open and a request arriving from outside the app — where any window the user can see is a reasonable place for it.

## Why does the web view claim to be Safari while sign-in claims to be Cirruscope?

Because the two strings are read by different things for different purposes, and each one has to be what its reader expects.

Nextcloud checks a browser by its user agent and warns about one it does not recognize — Talk shows a banner of its own.
A `WebPage` left alone names no browser at all: it reports `Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)` and stops, with neither a `Version/` nor a `Safari/` token, so the warning appears.
Naming the app in that spot only changes which browser the warning names, which is how the Mac shipped the same bug (issue #15) before its web view was given `applicationNameForUserAgent` in [`Main.storyboard`](./macOS/Base.lproj/Main.storyboard).
[`SafariUserAgent`](./iOS/Web/SafariUserAgent.swift) does the same on iOS, completing the string into one Safari really sends — and it derives `Version/` from the running system rather than writing it down, because Safari's marketing version on iOS is the system's own and the Mac's frozen `Version/18.0` is now a claim about a Safari that has not shipped in years.

Sign-in keeps the app's own name, and has to.
Login Flow v2 names the app password it issues after the `User-Agent` of the request that began the flow — Rainmaker's, from [`ServerConnection.userAgent`](./Core/ServerConnection.swift) — and that name is what the user later reads in their security settings when deciding what to revoke.
A password called `Version/26.5 Mobile/15E148 Safari/604.1` would be unrecognizable there.
So the app is Cirruscope to the endpoints it calls itself and Safari to the pages it renders.
[`SafariUserAgentTests`](./iOSTests/WebView/SafariUserAgentTests.swift) pins the iOS web view's half against a real `WebPage` rather than against a belief about what WebKit does with what it is handed: a page left alone names no browser, and one given the app's completion reports Safari of the system's own version and never Cirruscope.
Nothing tests the sign-in half, which is `InfoPlist.applicationName` passed through unchanged.

## Why does Cirruscope rasterize the server's app icons itself?

Because neither platform will do it, and the alternatives cost more than the renderer does.

A Nextcloud server names each of its apps' icons as an SVG — `NavigationItem.icon` answers `/apps/files/img/app.svg` — and that is the only per-app icon it offers.
`UIImage(data:)` returns `nil` for an SVG and ImageIO advertises no SVG type on either platform.
macOS is the odd one out: `NSImage(data:)` does decode one, through a private `_NSSVGImageRep`.
That is a trap rather than a solution, and worth writing down because the next person to try `NSImage(data:)` will find it works: it is undocumented, it has no counterpart on iOS, and leaning on it would mean the Mac showing icons while the iPhone showed placeholders.

A library was the other option and is a large dependency for what the corpus turned out to be.
Measured across all 44 navigation icons of a stock Nextcloud 34: 43 `<path>`, 7 `<rect>`, 2 `<g>`, and nothing else — no `<mask>`, no `<clipPath>`, no `<defs>`, no gradients, never more than one path per file, and a white fill in every case but two.
[`Core/RemoteAssets/SVG/`](./Core/RemoteAssets/SVG) reads that much and the rest of SVG's basic shapes (`<circle>`, `<ellipse>`, `<polygon>`, `<polyline>` and `<line>`), with transforms and painting properties inherited down the tree.
It keeps only the silhouette: a shape counts when it is filled or stroked with anything but `none`, and the document's own colours are dropped, because most places these icons appear want a template that takes the tint of whatever shows it.
An element it does not know is skipped rather than failing the document, and a document is refused outright only when it is not XML, names no coordinate system, paints nothing, or carries a `d` attribute it cannot read, in which case the icon falls back to a placeholder.
The whole of it is smaller than the API surface a general-purpose SVG library would add, and it needs no network, no view, and no main actor — which is what lets an icon be drawn where it is asked for synchronously, as the Keyboard Shortcuts table rows and the App Intents entities both are.

The accepted limitation is that skipping is not refusing, so an icon drawn with more than that subset can come out as a wrong glyph rather than as a placeholder.
A gradient fill is painted as solid ink, a shape inside `<defs>`, `<clipPath>` or `<mask>` is painted as though it were drawn directly, and a `<use>` or `<text>` element contributes nothing.
That is accepted because the stock corpus uses none of them, and because refusing every element the renderer does not know would turn a harmless `<title>` or `<metadata>` into a missing icon.

## Why the apps' own SVGs, and not the theming icon endpoint?

Because `/index.php/apps/theming/icon/{app}` answers with the wrong picture, not with a small one.
It returns a 512×512 PNG — ample — but what it draws is the *touch icon*: the theme's primary colour as a rounded square with the glyph knocked out of it, the thing a home screen shows.
A menu listing ten of those shows ten coloured tiles.

The app's own SVG is the glyph alone, and being monochrome it can be a template image, which is the property that actually matters in a menu: it takes the tint of the appearance it is drawn in and inverts when its row highlights, exactly as one of the system's own symbols does.
A PNG could do neither.

## Why does fetching something a server named require a same-origin URL?

Because the path is chosen by the server and the request carries the user's app password.

Both halves are reasonable alone.
Nextcloud describes its own resources by path — `"/apps/files/"` for where an app lives, `"/apps/files/img/app.svg"` for its icon — and Cirruscope requests them with HTTP Basic authentication so they work on an instance that restricts them.
Together they are a credential-harvesting primitive: an app that is compromised, or simply malicious, can name `https://evil.example/x.svg` and be handed the app password in an `Authorization` header.

[`SameOriginURL`](./Core/SameOriginURL.swift) is therefore what a path resolves into, and what everything attaching credentials takes.
Anything landing on a different scheme, host, or port — including the protocol-relative form, which reads like a path and is not one — does not produce a value at all.
The rule is then enforced by the type system rather than by remembering to check, which is the difference between a rule and a habit; it also covers the navigation `href`, which has exactly the same exposure and is resolved the same way on both platforms.

## Why does the web view intercept the sign-in and sign-out routes instead of just displaying them?

Because both are the server telling the app something about the session, and neither is something the user can act on inside the page.

Nextcloud's sign-in form is where the server sends any unauthenticated request for a page, and the web view's browser cookie expires on the server's schedule rather than the app's — reopen the app the next morning and the first navigation is redirected there.
That says nothing about the app password Cirruscope holds, and the form itself is a dead end: signing in happens natively through Login Flow v2, not in the page.
So the navigation is cancelled and the page the request had been for is re-requested with the app password attached, exactly as the first load of the session already does.
The user sees the page they left.

Sign-out is the mirror image, as long as it is the user who asks for it.
Nextcloud's own "Log out" would end the browser session while leaving the app holding a perfectly good app password, so the user activating it is widened into an app-level sign-out.
The Mac's stylesheet hides that entry (see "Why does Cirruscope hide "Log out" in Nextcloud's account menu?"), but any other link to the route is widened the same way.
Because the navigation is cancelled, the server never processes the request, which is why the app has to revoke that password itself.
The page can also navigate to the same route on its own, and that is not the user asking for anything, so it is cancelled with the account kept (see "Why does the app ignore the sign-out route when the page navigates there on its own?").

The interesting part is what happens when the retry does not seem to work.
A second redirect to the sign-in form soon after the retry looks like the app password being refused, and both apps once read it that way, but it never is: Nextcloud answers a page request carrying credentials it refuses with HTTP 401, not with a redirect to the form.
Such a redirect is only a reason to ask the server, and only the server's HTTP 401 signs the account out (see the next entry).
Getting the bookkeeping around it wrong signs people out of working accounts, and both apps once did, each in its own way, which is why the decision lives in [one shared type](./Cirruscope/SilentRetryBudget.swift) that answers every event of a lapsed session with the step to take next, taking the time as an argument so its suite can state it.
Recognizing the routes is [shared too](./Cirruscope/NextcloudSessionRoute.swift), and anchored immediately below the instance's web root: matching on the last path component instead — which macOS did — means a file a user named `logout` revokes their app password.

## Why does the web view ask the server whether its app password still works before signing anyone out?

Because all a web view can do on its own is infer that the app password was refused, and on 2026-10-09 that inference signed a user out of an account whose app password the server still accepted.

A page already on screen does not know that its browser session has lapsed: its periodic requests start being answered with HTTP 401, and Nextcloud's own page script answers each of them by clearing the page's storage and navigating to the sign-in form (see "Why does the web view ignore a Nextcloud page clearing its local storage?").
The web view cancels that navigation and re-requests the page with the app password, as the previous entry describes, but the stale page keeps running until the new one replaces it.
If its script navigates again while the app's load is still waiting for its navigation-policy decision, WebKit drops the app's load without telling any delegate, and the script's next redirect looks exactly like the retry having been refused.
A starved main thread, with the display off and the app under App Nap, stretched that window from a moment to minutes.
That is what happened on 2026-10-09: the browser session lapsed during the night, and the Mac app signed the account out while its own requests with the same app password were still being answered with HTTP 200.
iOS decided the same question the same way.

The signal could only ever be wrong, since Nextcloud answers a page request carrying refused credentials with HTTP 401, not with a redirect to the sign-in form.
So the web view only suspects, and one authenticated request decides.
`ServerConnection.verifyAppPassword(at:as:)` asks the server's API once, with the app password and without cookies, and only an HTTP 401 to it is an [`AppPasswordVerdict`](./Core/Account/AppPasswordVerdict.swift) of `rejected`; a timeout, a captive portal or a server in maintenance keeps the account.
A retried page that is itself answered with HTTP 401 asks the same question rather than signing out on the spot.
[`SilentRetryBudget`](./Cirruscope/SilentRetryBudget.swift) decides when to ask and what follows, answering every event with a [`SilentRetryStep`](./Cirruscope/SilentRetryStep.swift) both apps act on, and its suite holds it over arbitrary sequences of events to the one invariant that only a `rejected` answer signs out.
[`ScriptNavigationSupersessionTests`](./Tests/WebView/ScriptNavigationSupersessionTests.swift) measures the WebKit half with a real `WKWebView` through [`ScriptNavigationSupersessionProbe`](./Tests/WebView/ScriptNavigationSupersessionProbe.swift), so the fact this design rests on is pinned rather than restated.

The cost accepted is that recovery is bounded by work rather than by patience.
An episode re-requests its page at most three times and asks the server as often, one question at a time unless the one in flight has gone unanswered for two minutes, and when the server cannot be asked or the page cannot be restored it holds instead, from a minute doubling up to half an hour.
Running out of attempts never signs anybody out: a wrong sign-out costs a new sign-in and everything it deletes, while an app password that really was revoked is caught by the first check that reaches the server.

Three other answers were rejected.
Telling the script's navigation from the app's own by navigation identity is offered only from macOS 27 and not at all by the SwiftUI `WebPage` the iOS app uses, and would still be an inference about the app password.
Quarantining the stale page with a content rule list until the retry lands would block a live page whenever the guess was wrong.
Asking the server's public capabilities, as `validate(_:)` does, proves nothing about the credentials, since they are answered without any, which is why the check asks who the credentials sign in as instead.

## Why does the iPhone sign out when the notifications endpoint refuses the app password, and only from the foreground?

Because that refusal is the server's own word, and an app that keeps showing a signed-in account the server no longer accepts looks broken rather than careful.
The Mac has always signed out on it, through its notification monitor, and still does at once.
The iPhone runs the same [`NotificationMonitor`](./Cirruscope/Notifications/NotificationMonitor.swift) while it is in front, and what a refusal leads to is the one thing the two apps hand it differently.

On the iPhone the monitor suspends itself and hands the refused account to `Store`, which asks once more before it signs out.
`ServerConnection.verifyAppPassword(at:as:)`, the check both web views make, is asked with the very account the monitor was refused for, and only [`AppPasswordVerdict.signsOut(askedAbout:signedIn:)`](./Core/Account/AppPasswordVerdict.swift) answering yes, a refusal of the account still signed in when the answer arrives, leads to `Store.requireSignIn()` and the alert that explains it.
Anything else keeps the account, a network that failed between the two requests included, and the monitor stays suspended until the app next comes to the front and starts it again.

The background refresh signs nobody out.
It runs on a schedule nobody watches, has no way to say why the account is gone, and touches no store by design, as [`NotificationRefreshTask`](./iOS/Notifications/NotificationRefreshTask.swift) records.
What it does on a refusal is clear the badge and disarm itself, leaving the notifications already delivered for a sign-out to withdraw, and the monitor the next activation starts meets the same refusal, confirms it and signs out with the explanation.
Activation re-arms the background refresh before that, so it stays armed whenever the refusal is not confirmed, and a confirmed refusal disarms it again as it signs out.
The cost is that a revoked password is only acted on once the user opens the app, which is the first moment anything about the account is on screen anyway.

## Why does the app ignore the sign-out route when the page navigates there on its own?

Because only the user choosing Nextcloud's "Log out" asks to sign out, while the page navigating there by itself is the browser session timing itself out.
On a server with `auto_logout` set, Nextcloud's own page script navigates to the sign-out route once nobody has used the page for the session's lifetime.
Both apps used to read every navigation to that route as the user's, so an app window left idle on such a server signed the account out and revoked its app password.

The two share an address and differ in how they began, which WebKit reports as the navigation's type.
Nextcloud's "Log out" is a plain link, and the user activating it reads as `.linkActivated`, while a script assigning the location reads as `.other`, as does a load the app starts itself.
[`SignOutRequest`](./Cirruscope/SignOutRequest.swift) treats only `.linkActivated` as explicit, both apps ask it before they sign anybody out, and every other type is cancelled with the account kept.
On the Mac, a link to the route that asks for a new window is decided in `createWebViewWith`, before any window exists, because the new window's own load would read as `.other` whatever the user did.
The context menu's "Open Link in New Window" reads as `.other` there too, exactly like a script's `window.open()`, so it is ignored along with it.
That is accepted on purpose: a sign-out the app misses costs the user one more click on the same link, while a wrong one costs a revoked app password and a new sign-in.

Letting the scripted navigation through would protect nothing.
The server's sign-out ends only the browser session, not the app password, and the app would sign that session straight back in, as it does every lapsed one.
Nextcloud documents `auto_logout` as a way for an inactive browser to log itself out, not as a limit on compromised sessions, and an app that keeps its app password in the Keychain is not a browser left open on a shared computer.

The limitation accepted is that a script calling `click()` on a link to the route also reads as `.linkActivated`, and so still signs out; Nextcloud does not do that.
Two other ways to tell the user's click from a script were rejected: WebKit's own user-gesture flag is private API, and a user script reporting trusted clicks would add a message whose ordering against the navigation decision is unverified.

[`SignOutRequestTests`](./Tests/WebView/SignOutRequestTests.swift) pins the decision, and [`SignOutNavigationTypeTests`](./Tests/WebView/SignOutNavigationTypeTests.swift) measures through [`NavigationTypeProbe`](./Tests/WebView/NavigationTypeProbe.swift), with a real `WKWebView`, the type WebKit reports for each way of reaching the route, the script's `click()` included.
A test cannot produce a trusted click, so the app's own script calling the link's `click()` stands in for the user.

Where an authentication app replaces "Log out" with its own single-logout address, that link is not recognized as a sign-out at all, which predates this decision and is unchanged by it, though the Mac's stylesheet now hides that entry like any other "Log out".

## Why does the web view ignore a Nextcloud page clearing its local storage?

Because the page clears it on the way to a sign-in the app never lets happen, and all the clearing ever took from the user was their preferences.

A browser signed in through Nextcloud's own form recovers quietly when its session lapses, while the web view, signed in with the app password, leaves the server nothing to recover the session from.
So when the session lapses under a page that is on screen, the page's next request is refused, and Nextcloud's page script clears everything the page keeps in the browser before sending it to the sign-in form, a measure meant for a browser left signed in on a shared computer.
The app cancels that navigation and signs the same account straight back in (see "Why does the web view intercept the sign-in and sign-out routes instead of just displaying them?"), so the user sees the page they left, without the preferences Nextcloud keeps in local storage, the emoji picker's skin tone and frequently used emojis among them (issue #143).
A Mac left asleep long enough lapses the session, so this happened routinely and went unnoticed until somebody opened the picker.

Both apps therefore install [a script](./Cirruscope/Scripts/LocalStorageRetention.js) at the start of every document that makes clearing a storage area do nothing.
Nothing is lost by it: every sign-out the app makes, Nextcloud's own "Log out" included, erases all website data natively, and the clearing Nextcloud does on the way out never runs, since the app cancels that route before the server sees it.
The app holds a single account, so what a page keeps can never belong to somebody else.

The script replaces the method local and session storage share, so session storage is kept as well, which costs nothing, since it ends with the web view.
It runs in the main frame alone, so a frame embedded from another origin, such as an office editor, keeps the method it was given.
The trade-offs accepted are that a Nextcloud app clearing its own storage on purpose now silently keeps it, and that clearing item by item would still get through; what a page keeps in its databases is deleted with the lapse as before.

Two other answers were rejected.
Keeping the browser session alive narrows the window but cannot stop the server from ending it, as it does across an upgrade.
Keeping only the keys Nextcloud's own storage library marks as persistent would still lose the frequently used emojis, which the picker's underlying component writes directly.

[`LocalStorageRetentionTests`](./Tests/WebView/LocalStorageRetentionTests.swift) measures through [`LocalStorageClearProbe`](./Tests/WebView/LocalStorageClearProbe.swift), with a real `WKWebView`, that a script installed this way decides what the page's own call does.

## Why do the keyboard shortcuts and appearance settings outlive a sign-out, when everything from the server does not?

Because they are what the user set up on this Mac, and nothing about a session or a server is theirs to delete.

A sign-out — the user's own Log Out, or the one the app performs when the server rejects its app password — deletes everything that came from the server: the account, its server apps, conversations, notes and collectives, the cached pictures, the widget's saved feed, the record of notifications already seen and the credentials, and withdraws every notification the app delivered.
That includes the app list, which a sign-out has no business keeping: menus offering a server nobody is signed in to are a bug, not a convenience.
The keyboard shortcuts and the two appearance choices are different in kind, and the same on every sign-in, so having to set them up again after each one is the cost a sign-out must not impose.

They therefore belong to the device rather than to the account.
A [`KeyboardShortcut`](./Cirruscope/Persistence/Models/KeyboardShortcut.swift) is keyed by the Nextcloud app identifier it opens — `files` → ⌘1 — with no relationship to an account, a server or an app record, and the appearance choices are a [`DevicePreferences`](./Cirruscope/Persistence/Models/DevicePreferences.swift) record of their own.
Deleting the account at a sign-out leaves both alone, and there is one sign-out rather than two: the Mac's Log Out, the Mac's forced sign-out and both of iOS's run the same `AccountStore.disconnect()`.
Both apps also finish a sign-out that did not complete, at launch: a store that still names a server while the Keychain says, for certain, that no credential is left for it is what `1.1.0`'s forced sign-out left behind, and the menus and Spotlight would otherwise go on offering a server nobody is signed in to.
A Keychain that merely could not be read is not that, and asks for a sign-in without deleting anything.
Nor is a credential still waiting in the Mac's file-based Keychain, which the move at launch could not carry across: that asks for a sign-in the same way, and the next launch tries the move again (see "Why are the credentials in the data-protection Keychain on the Mac as well?").
The reverse — a credential with no account, which a store rebuilt empty after a failed open leaves behind — is repaired rather than signed out: the Mac adopts the credential, as iOS always has.

A shortcut applies wherever and whenever the connected server offers an app with its identifier, which is the point and also the accepted cost.
Signing in to a different server inherits the shortcut for every app the two have in common, Files on one being Files on the other, which is what a user who set up ⌘1 for Files wants.
While no server offers the app, its shortcut reaches nothing, takes part in no conflict and is named as nobody's occupant, and the Keyboard Shortcuts tab, which lists only the offered apps, cannot show it either; it applies again the moment a refresh lists the app.
That can produce a duplicate — the returning app's shortcut may since have been recorded for another app — and the rule for stored duplicates already in place decides it: the first app in menu order keeps the combination, and the other shows as unassigned rather than having anything deleted behind the user's back.

They live in the same SwiftData store as the server's data, not in `UserDefaults`, because the store is what migrates and is quarantined as a whole, and a choice the user made should travel with it rather than beside it.
Moving them out of the account is not something SwiftData can infer, so the store crosses into `SchemaV3` through an intermediate step that writes each shortcut's app identifier and the appearance choices into the store before the relationship and the account's attributes are dropped; the account itself survives the upgrade, which must not sign anybody out.

## Why does the Mac app not remember whether it opens at login?

Because macOS already does, and the user can change it there as well.
System Settings lists every app that opens at login and lets the user remove it, without telling the app, so a copy kept beside the other settings would sooner or later show a switch that is on for an app that no longer opens ([#170](https://github.com/i2h3/cirruscope/issues/170)).
The "Open at Login" switch in the General settings therefore asks macOS each time it appears and each time the app comes back to the front, and stores nothing.

It is off until the user switches it on, and the app never suggests it, because what opens at login is the user's decision.
It outlives a sign-out as the keyboard shortcuts and appearance settings do, being a choice about this Mac rather than about an account.

The cost accepted is that the app does not always have the last word.
Where macOS wants the user's approval before it opens Cirruscope at login, only System Settings can give it, so the switch goes back to off and that pane opens instead.

## Why does a refresh ask again, as it writes, whether its account is still signed in?

Because a sign-out does not stop a refresh already under way, and what such a refresh brings back belongs to an account that is gone.

A refresh fetches with a server whose credentials were captured when that server was built, and the sign-out revokes the app password on the server without waiting for the answer.
A fetch begun a moment before the sign-out can therefore succeed a moment after it, and every write used to happen regardless.
Each upsert creates the account record when there is none, so the old server's apps, conversations, notes and collectives landed in a fresh account with no address, the Spotlight indexers donated them again, and the store a sign-out had just emptied was full.

So the question is asked again at the moment of writing, of what holds then, and [`RefreshAdmission`](./Cirruscope/Persistence/RefreshAdmission.swift) answers it.
The Keychain's credentials must be the very ones the fetch was made with, and the store must also still record the server fetched from.
Recording that address is the exception, and asks the Keychain alone: it is how a store that lost its address is repaired, so the store's answer is the one thing that cannot be required to agree.
The address alone is not enough: signing out and back in to the same server, perhaps as somebody else, stores new credentials under the same address, and a refresh begun before would write the first account's data into the second's.
The answer and the write happen in one turn of the main actor, which is where the store and every sign-out run, so no sign-out can fall between them.
Deletions are asked about too, since a `404` from a server nobody is signed in to says nothing about the account that is.

A refresh also asks before each fetch, so one a sign-out overtook stops sending the signed-out account's app password rather than only discarding what comes back.

Two things outside the store are put right as well, the first by a weaker rule.
A download a sign-out overtook lands in caches the sign-out has already emptied, so a refresh empties them again once its downloads are done, but only if nobody at all is signed in by then: emptying them from under an account that is signed in would cost it its icons and pictures until the next refresh.
The cost accepted is that a download overtaken by a sign-out and then a quick sign-in stays until the next sign-out, under a key naming the old server or account.
And the Spotlight index takes one donation at a time, in the order they were asked for: two overlapping ones could finish in either order, and a donation still adding a signed-out account's entries could land after the one removing them.

A token the store hands out and bumps at every sign-out was the alternative, and it was rejected because it answers a different question.
It says whether a sign-out happened, not whether the account is signed in, so it would admit a refresh begun after a sign-out with a server built before it, and it would need every write in the store to take one.
The cost accepted is a Keychain read on the main actor before each fetch and each write: a handful per refresh, and two more for every collective, whose pages are fetched and written one collective at a time.

## Why do paths the app knows append to the server address instead of resolving from its root?

Because the two kinds of path are not the same kind of thing, and treating them alike produces a link that works everywhere except where it matters.

Nextcloud writes its own web root into every address it names.
An instance installed in a subdirectory answers `"/nextcloud/apps/files/"` for where an app lives, so resolving that from the server root is what puts it back where the server meant.
A path the *app* knows — Talk's `/call/<token>`, the Notes route, the account settings page — carries no such prefix, so resolving it the same way produces `https://example.com/settings/user` on an instance served from `https://example.com/nextcloud`: a live page, on the right server, with nothing to do with the account.
The origin proof does not catch it, because the origin is right.

That failure is the reason the rule is in the type rather than in a convention.
`SameOriginURL` has two initializers: one resolves, for what the server named, and one appends components, for what the app knows.
A caller holding a `"/settings/user"` literal has already made the decision the second initializer exists to take away, so it takes components — the broken form cannot be expressed.
It shipped in the iOS account menu and was very nearly shipped in the Talk conversation route; a subdirectory-install test caught the second, and every route now has one.

The appending form also refuses a `.` or `..` component, which is less obvious and was found by review rather than by design.
Appending escapes a slash but passes a dot segment through, so two `..` in a row resolve to a path outside the instance's web root while remaining on its origin.
The components reaching it are often the server's own values — a collective page's `filePath`, split on `/` — so without that refusal a server could name a path outside its own installation and be handed the account's app password for it.

## Why is anything off the server's origin handed to the system rather than shown in the web view?

Because the web view carries the account's session, and because a page shown inside the app borrows the app's window and the trust that comes with it.

The rule is [one shared decision](./Cirruscope/WebViewDestination.swift) on origin — scheme, host and port together.
Host alone is not enough, and that is not theoretical: it was what both apps compared, so a plain-HTTP listener or a differently-ported service on the very machine the server runs on counted as the server, and could be loaded in a window that attaches the app password.
The same comparison guards the `redirect_url` the sign-in retry follows, the link a tapped notification opens in either app, and the request a download is re-issued as.
It also decides which page either app gives the camera and the microphone without a prompt of the web view's own, in [`MediaCaptureDecision`](./Cirruscope/MediaCaptureDecision.swift), which on the Mac used to compare hosts as well.
There it is asked of the frame requesting them as well as of the page, because a frame is not held to the navigation rule, and one from another origin can sit inside the server's own page.

Deciding by origin also answers what to do with an address that is not a page at all.
A `tel:` or `mailto:` link is not the server's, so it goes to the system, which is how it reaches the app that can act on it.
The exceptions are the schemes a document uses on itself — `about:`, `blob:`, `data:`, `javascript:`, `file:` — which mean nothing outside WebKit and stay there.
Nothing guesses which schemes the machine can open: macOS asks Launch Services and iOS asks SwiftUI's `openURL` and reads its answer, and anything the system declines is handed back to the web view rather than silently swallowed.

## Why does Cirruscope hide "Open locally" in Nextcloud Files?

Because it promises to open a file on the device, which Cirruscope cannot do, and hands that promise to an app nothing guarantees is there.

Nextcloud Files offers "Open locally" ("Edit locally" before Nextcloud 32) for a single file or folder the user may change.
It asks the server for a short-lived token, points the page at an `nc://open/…` address, and then shows a dialog saying the file should now be open on the device, because the page cannot tell whether anything happened.
Only the Nextcloud desktop client claims `nc:`, and only for an account it has set up itself.
On the Mac the address is offered to Launch Services like any other address that is not the server's, so the entry worked with the desktop client installed and failed without it.
On iOS it can never work, the Nextcloud iOS app claiming `nextcloud:` rather than `nc:`.
Cirruscope keeps no local copy of the account's files, so it has nothing to open the file with until it integrates the account into the file system ([#1](https://github.com/i2h3/cirruscope/issues/1)), and that is when the entry comes back.

Both stylesheets therefore hide the menu item, keyed on the action's identifier `edit-locally`, which stayed the same when the label changed.
Refusing `nc:` navigations in [`WebViewDestination`](./Cirruscope/WebViewDestination.swift) instead was rejected: that rule deliberately never guesses what the machine can open, and Nextcloud's dialog would claim success all the same.
Since Nextcloud 35 an administrator can switch the action off for the whole server (`local_client_integration` in the files app's configuration), but that is the server's decision for every client, not the app's.

The cost accepted is that someone who runs the desktop client beside Cirruscope loses a shortcut that worked for them on the Mac, which a browser still offers.
And because a stylesheet can hide an entry but not remove it, the arrow keys still step onto the hidden one, with one key press that seems to do nothing.

## Why does Cirruscope hide "Log out" in Nextcloud's account menu?

Because Cirruscope is a client rather than a browser, and signing in is meant to happen once (issue #145).
The web view widens Nextcloud's "Log out" into signing the account out of the app, which revokes its app password and deletes everything the app keeps from the server, and that entry sits one stray click below the profile and the settings.
Signing out stays deliberate in the app's own "Log out" under Settings… > General.

The Mac's stylesheet therefore hides the entry, keyed on its identifier `logout` rather than its label or address, so it stays hidden in every language and where an authentication app points the entry at an address of its own.
The interception of the sign-out route stays as it is (see "Why does the web view intercept the sign-in and sign-out routes instead of just displaying them?"), because a link elsewhere on the server, or the page's own script, can still reach it.

The cost accepted is that someone used to logging out of Nextcloud in a browser has to find the app's own button instead.

The iOS stylesheet has no such rule, since it hides Nextcloud's header, the account menu with it, and the app's own Account menu in the toolbar takes its place.

## Why does the Mac web view drop some items from its context menu instead of replacing the menu?

Because those items do not belong in Cirruscope, and dropping them keeps every other item exactly as the system builds it.

Right-clicking a link in the Mac web view offers "Open Link", which navigates the page the link is on, beside "Open Link in New Window", and "Download Linked File".
Safari and the other browsers have no "Open Link", so it collided with muscle memory and convention, and a menu item downloading the linked file has no place in Cirruscope's interface.
Right-clicking a page offers "Back", "Forward" and "Reload", which move the web view closer to a browser than to the app it is meant to feel like, and the View menu keeps all three.
User feedback asked for all five to be gone.
A click on an empty part of a page offers nothing but those three, so it now shows no menu at all, which is how an app behaves.
The Mac gives a web view no delegate for its context menu.
The one the iOS web view has is for iOS alone, and what it asks for is a whole menu, with no way to start from the default one.
So the Mac web view is a [small subclass](./macOS/Web/CirruscopeWebView.swift) that lets the system build the menu and removes those items right before it is shown, and the separators they leave behind with them.
Everything else the menu holds stays, localized and current, without the app having to track it, including whatever a later macOS adds.

The trade-off is that the items are recognized by identifiers the system sets on them but does not document.
A macOS release that renamed one would quietly bring its item back, and nothing would break.
Nothing tests it, since the menu only exists while a real web view is being right-clicked, so the first right-click on a link after a new macOS release is the check.
iOS is untouched: its web view is SwiftUI's, which offers no way to trim a menu.

## Why does a Spotlight tap resolve what it opens by entity *type*, and refuse a selection that carries no type?

Because an identifier is unique within a type and not across them, and reading one without its type is how four of the five kinds of result came to open nothing at all.

Tapping a donated Spotlight result does not run the matching `Open…Intent`.
The system foregrounds the app and hands it a `CSSearchableItemActionType` activity, and recovering what was picked is the app's job.
Reading only the identifier and looking it up as a server app is how every conversation, note, collective and page came to open nothing: the app came forward and sat there, silently.
It read as Spotlight being broken rather than as the app refusing something, which is exactly what an unlogged early return looks like from outside.

The type travels with the identifier: the activity's `userInfo` holds one string under `CSSearchableItemActivityIdentifier`, of the form `<EntityTypeName>/<identifier>`.
[`SpotlightSelection`](./Cirruscope/AppIntents/SpotlightSelection.swift) splits it at the first `/` and switches on the type name, matched against the entity types' own names, and the numeric types are parsed back from the text the identifier arrives as.
A selection with no type in front of its identifier, no identifier after its type, or a type the app does not donate is **refused rather than guessed**.
Without a type, `42` is a note and also a collective and also a page, and the app would be picking one of three things the person did not ask for.
A refusal at least says so in the log.
Why the string is read directly, rather than through App Intents, is the next entry.

The resolution itself lives in one place, [`EntityActivation`](./Cirruscope/AppIntents/EntityActivation.swift), which the intents use too.
That is not tidiness: a collective page whose address cannot be built opens its collective instead, and a fallback that applied to the Shortcuts action but not to the Spotlight result would be one feature behaving two ways depending on where it was reached from.

## Why does the app read a Spotlight selection's identifier itself instead of asking App Intents to?

Because `EntityIdentifier(activityIdentifier:)` is not a parser, and what it actually consults can be an app from two months ago.

Spotlight hands over one string, `<EntityTypeName>/<identifier>` — a real one seen in the field is `CollectivePageEntity/4012700`.
The SDK appears to offer exactly the right tool for reading it, and using that tool meant every selection but a server app's was refused with `CollectivePageEntity is not a registered AppEntity identifier`, while the running app's own extracted metadata listed all five entity types.

The initializer turns out to be a synchronous round trip into `linkd`'s App Intents index, which answers from whichever bundle Launch Services calls canonical for the bundle identifier.
On this machine that was one of nine registrations of `de.i2h3.cirruscope` — an archive from July whose metadata registers a single entity — and `linkd` logs `Found existing canonical bundle with matching hash, skipping` rather than re-reading anything, so rebuilding does not help.
Reproduced from scratch in a throwaway app with two invented entities, where both were refused and the log carried the identical message, so this is the mechanism rather than anything about this project.

Reading the string directly is not a shortcut around a check.
The type names it is matched against are this app's own metatypes, and the five it knows are the five it donates; anything else is refused with a line saying so.
The difference is which registry is consulted — one that certainly describes the app that is running, rather than one that describes whichever copy a developer's machine happens to prefer.

`NSUserActivity.appEntityIdentifier` is not consulted either, for a plainer reason: it cannot answer.
Assigning one leaves `userInfo` empty, because it is held out of band and does not survive the crossing, and an activity carrying only `CSSearchableItemActivityIdentifier` — exactly what Spotlight delivers — answers `nil`.
Reading it would also make the same failing call.

## Why does Spotlight not search the server as the person types?

Because Spotlight's own result list only shows what an app donated in advance, and the one hook that does run at query time belongs to file sync, which is not this app's job.

Spotlight never tells an ordinary app what is being typed.
Everything Cirruscope shows there — server apps, notes, collectives, pages and conversations — is donated in advance and matched by Spotlight itself.
So anything the app has not fetched cannot appear, however well the server's own search would find it.

Two kinds of app code do run at query time, and neither reaches that list in a way worth building on.
A File Provider extension can answer Spotlight's term itself (`NSFileProviderSearching`), but only on the Mac, only with files, and only with files that same extension syncs.
Opening such a result gives a local copy of the file, not the server's page, and building it would mean duplicating the Nextcloud desktop client for one search feature.
App Intents string queries are asked live too, but only where the system resolves a typed entity: in Shortcuts and in the parameter field of a Spotlight action, never in Spotlight's own results.
The app's queries answer those from the local store.

So the app waits until Rainmaker can reach the server's search, across every kind of result it offers rather than files alone ([i2h3/rainmaker#68](https://github.com/i2h3/rainmaker/issues/68)), and the question is revisited then.
The likely first use is a string query that asks the server, which reaches Shortcuts and Spotlight actions on both platforms.

The cost accepted is that Spotlight only finds what the app has already fetched.
A file, a calendar event or a Talk message the app does not index can only be found with the web view's own search.

## Why is a conversation picture the app cannot draw remembered on disk?

Because the alternative was asking the server about most of an account's conversations on every single launch.

Talk answers its avatar endpoint with an SVG for every generated icon and every emoji avatar, and this app reads SVG only far enough for the monochrome app glyphs Nextcloud ships.
Those answers are refused, and the refusal used to be remembered only in memory — deliberately, with the reasoning written down: a moderator uploading a photograph should see it appear, and a process ending bounds how long the app can be wrong about it.
That reasoning was sound and the cost was not counted.
On an account whose conversations are mostly groups, it meant re-requesting nearly every avatar at every launch, which is most of what made the first refresh slow enough to notice.

The verdict is now a zero-length file under the same cache key.
The key already carries the conversation's avatar version, so a moderator's new picture is a different key and the old verdict simply does not apply to it.

That is not sufficient on its own, and the insufficiency is the interesting part.
For a one-to-one conversation the server derives the avatar version from the path of a *generic icon*, so it is identical for every such conversation and never moves — which is precisely the case where the picture is a person's photograph and most likely to change.
Persisting the verdict without a bound would make a colleague's newly uploaded photograph invisible forever.
So every answer, bitmap or refusal alike, is trusted for a week and then asked again.
The marker must not ship without that bound.
The copy of a refusal kept in memory carries the answer's date too, taken from the file rather than from the moment the file was read: every launch reads every conversation's answer, and a refusal dated to the read would renew itself at each one and never be asked about again.

## Why do notes, collectives, pages and conversations wear the owning app's icon in Spotlight?

Because a result's first job is to say what kind of thing it is, and the picture says that before the words do.

An entity donated without artwork is drawn with Spotlight's own generic mark — which is what [`ServerAppEntity`](./Cirruscope/AppEntities/ServerAppEntity.swift) argues is better than an app inventing a second placeholder, and it is, right up until there is something real to draw.
There is: the server publishes an icon per app, the app already caches and rasterizes it for the menus, and a Nextcloud serving Notes at `/apps/notes/` has told us the identifier that icon is filed under.
So a note wears the Notes mark, a conversation Talk's, and a collective and its pages the Collectives mark, all on the same white plate a server app already wears — for the same reason it wears one, the plate being what makes a bitmap that leaves the process legible in both appearances.

Every note looking alike is the intended result rather than a compromise.
That is how a set of search results normally reads, and the alternative for a note is its title drawn as a picture, which is the title again.

The two places where something better exists get it.
A **collective** that somebody gave an **emoji** wears the emoji instead, drawn into the same plate through Core Text, and each of its pages wears that same emoji rather than its own.
A page's own emoji is already the first thing in its title, while its collective's says which of several collectives the page came from, and that is what a row of results is actually being told apart by.
A **conversation** wears its own picture where Talk sends one as PNG or JPEG.
Neither is tinted: the plate's glyph colour exists to make a monochrome silhouette legible, and applying it to an emoji or a photograph would throw away what makes either recognizable.

## Why are Talk conversation avatars fetched after the conversations rather than with them?

Because the list is worth having before the pictures are, and the pictures cost a request each.

A conversation's avatar is not part of the conversation list: it is a separate endpoint, one call per conversation.
Fetching them before persisting would hold the whole domain — and the Spotlight results that depend on it — behind as many round trips as the account has conversations.
So the conversations are stored and announced immediately, the pictures arrive behind them, and the list is announced a second time only if something new was actually cached.
That is the arrangement the server apps' icons already use, and the second announcement is what puts the pictures into the index without waiting for the next launch.

Only PNG and JPEG are kept.
The server answers this endpoint with an SVG for every generated icon and every emoji avatar, and this app's SVG reader is deliberately only big enough for the monochrome app glyphs Nextcloud ships.
An answer that cannot be decoded is recorded as a zero-length file under the same cache key and, like every answer, trusted for a week before it is asked again — otherwise every launch re-requests a picture for every conversation the server draws itself, which on an account of group conversations is most of them — and the Talk mark stays in place, which is a correct picture rather than a wrong one.

The cache key carries the server, the account, the token and the avatar version, and names the light variant, the only one fetched: the donated artwork is opaque so that one bitmap is right in both appearances, and a dark variant would be a request per conversation for a picture nothing draws.
Every part earns its place and the two that look redundant are the ones that do: the account, because a one-to-one conversation's picture is of *the other party* and so depends on who is signed in, and the version, because it is the only signal that a moderator changed a group's picture.
Rainmaker states outright that the version alone is not enough — for a one-to-one conversation the server derives it from a generic icon's path, so it is identical everywhere and never moves.

## Why does the account's picture come from the identifier the server reports rather than from the name it signs in with?

Because the picture belongs to the account, and the account is not always called what it signs in as.
A server can accept an email address or a login of a directory service as the name to sign in with, while it keys the account, and its picture, by an identifier of its own.
Asking for the picture by the sign-in name works only where the two happen to agree, and quietly shows the placeholder everywhere else.

## Why is a Nextcloud app's icon a little window in Spotlight, but a bare glyph in the menus?

Because those two surfaces draw the same bytes in opposite ways, and only one of them will tint them.

An icon in the View menu or the Keyboard Shortcuts tab is an `NSImage` marked `isTemplate`, so AppKit reads only its alpha and colours it for the appearance it is drawn in — the glyph is black on a light menu and white on a dark one without the app doing anything.
An icon donated to Spotlight or the Shortcuts app is a PNG that leaves the process, and whatever composites it draws it literally.
Handing the same black glyph to both meant Spotlight results were black on near-black in dark appearance and all but invisible, while light appearance looked perfect.

The obvious fix is the one the SDK appears to offer.
`CSSearchableItemAttributeSet` has three thumbnail members — `thumbnailData`, `thumbnailURL`, and `darkThumbnailURL`, the last documented as *"preferred in dark appearances"* and the only light/dark image pair anywhere in the SDK.
**It does not work.**
A throwaway sandboxed app indexed one item three ways — the two URLs alone, the bytes alone, and all three together — and only the bytes were ever drawn: the URL-only row showed no image at all and the all-three row showed the bytes.
That held with the files inside the app's own container and with them in `/tmp`, and with the app registered in Launch Services, so it is not a sandbox or a resolution problem.
`thumbnailURL` and `darkThumbnailURL` are therefore left unset, since setting them achieves nothing, and `DisplayRepresentation` offers no appearance variant either — one `image` slot and nothing else.

That leaves the pixels themselves, and the answer has to be **opaque**: an image that does not depend on what is behind it is correct in both appearances at once, from a single bitmap, with no second donation and no re-indexing when the appearance changes.
Which matters more than it sounds — an appearance switch usually happens while the app is not running, so any mechanism that re-donates on that signal would be right only by luck.

The artwork [`ServerAppIconThumbnail`](./Cirruscope/ServerAppIconThumbnail.swift) draws is a small white window: three traffic lights in the top-left corner, the app's glyph centred in the body below them in the secondary label colour, and a soft drop shadow.
It echoes the app's own icon, which is also a window, and gives a Spotlight row something recognizable at a glance where a bare glyph read as a smudge.
The shadow earns its place by working in only the appearance that needs it — it lifts the white plate off Spotlight's near-white light background, and in dark appearance it vanishes into the background by itself, where the white body already contrasts strongly.
It is drawn at one fixed size, 64 points into a bitmap twice that in pixels, which is larger than Spotlight or the Shortcuts app is known to draw it, since both choose their own size and scaling down is the direction that costs nothing.
Every measurement in it is a fraction of that edge, so changing the size would rescale the artwork rather than rearrange it.

Three other candidates were drawn with real icons at the size Spotlight renders them, and the first two were rejected on the evidence rather than on taste.
A **light plate with no shadow or border** is invisible in light appearance: it dissolves into Spotlight's own background, leaving the glyph alone and the bug's better half intact — which is what the shadow exists to prevent.
A **mid-grey glyph with no plate** is legible on both and preserves the original look, but trades the crisp black the bare glyph had in light appearance for something washed out, paying on the surface that already worked.
A **flat plate in the app's accent colour** was tried first; it works, and was set aside only because a window says what these things are and a coloured square does not.

The plate is drawn in code rather than loaded from an asset catalog, which is worth recording because the catalog looks like the obvious home for artwork.
A vector imageset does work — `"properties": { "preserves-vector-representation": true }`, with a single image entry carrying no scale — but the shadow could not have lived there in any case, since the catalog rasterizes paths and fills and neither PDF nor SVG carries a shadow primitive through it.
The asset would therefore have held a rounded rectangle and three circles, while costing two files needing `REUSE.toml` entries and a copy of the artwork inside the widget extension, which compiles `Core/Assets.xcassets` and has no use for it.

The cost accepted is that Spotlight and the menus no longer show the same picture of the same thing.
That is the right way round: a menu row is a list of words with a mark beside it, where a window would shout, and a Spotlight result is an icon with a label, where a bare glyph is what looks out of place.

## Why do the server apps keep their icons in menus that now hide images?

Because in that one list the icon is part of how a row is found, and everywhere else in the menu bar it is not.

From macOS 27 and iPadOS 27 on, the system decides for itself whether the image beside a menu item is drawn, and for an app built against those SDKs it mostly decides not to.
On the Mac the rule is keyed to the SDK the app was linked against rather than to anything in its code: an app built with the macOS 26 SDK loses only its symbol images, one built with the macOS 27 SDK loses its bitmaps as well — and a downloaded server-app icon is a bitmap.
That is how the icons the View menu gained in #46 disappeared (issue #127) without a line of the icon code changing, and why it read as a regression on the branch that first required Xcode 27.
AppKit says as much in its own log, at info level: "Hiding non-symbol image … (process linked on macOS 27)".

Each platform lets an item ask for its image anyway — `NSMenuItem.preferredImageVisibility` and `UIMenuElement.preferredImageVisibility`, set to `.visible` — and the server-app items in the menu bar ask: on the Mac from the one factory that builds every server-app item, on an iPad from the View menu's commands.
Every other imaged item, the storyboard's Settings…, New Window and Downloads included, is left to the system.
Those glyphs restate their titles, which is exactly the decoration the new default is meant to remove, and AppKit treats an image set in Interface Builder more leniently than one set in code in any case.
A list of Nextcloud apps is different: the names are the server's, several are unfamiliar or third-party, and the mark beside each is the one Nextcloud's own web interface puts beside the same name, so the column is scanned by its marks.
Every row asks, the placeholder included: the default decides symbols and bitmaps by different rules, so asking only for the downloaded icons would leave the `app.grid` placeholder to a rule of its own, and the list would come to mix rows with an image and rows without — which it promises never to do.

On the Mac the request sits behind `#available(macOS 27.0, *)`.
That is the compiler's requirement rather than a second behaviour: the property is new in macOS 27, the app still deploys to macOS 26, and macOS 26 draws menu images without being asked.

SwiftUI has no modifier named for the property.
It has the label style, and turns `.titleAndIcon` into an element whose image is visible, `.titleOnly` into one whose image is hidden, and anything else into the automatic default.
That mapping was read out of SwiftUI's binaries rather than out of any documentation, so it is the kind of assumption that deserves checking on screen whenever the SDK moves.
The iPad's View menu applies `.labelStyle(.titleAndIcon)` to its server-app items.
The navigation bar's title menu is left to the default, which on iOS 27 still draws its images; should that change, moving the modifier into `ServerAppMenuItems`, which both menus share, covers both at once.

Two limits are accepted.
The SDK says the system "may still hide the image" even when asked, and the app does not fight that: the only stronger instrument is a custom view per item, which would mean drawing titles, key equivalents and highlighting by hand to overrule a decision the system deliberately reserved.
And the Dock menu still shows nothing — the same factory builds it, and the Dock draws it out of process and drops the image whatever it is asked for.
None of this is unit-tested: what AppKit and UIKit finally draw is not observable through a public API, so it is verified on screen.

## Why does the iPhone's background refresh post notifications, and keep nothing but a list of numbers?

Because the background refresh is the only moment the iPhone hears from the server while the app is closed, so it is where a new notification has to be posted, and because everything it does beyond that is one more thing that can fail where nobody can see it.
A background launch gets a short, unpredictable slice of time on a schedule no one can force, with no debugger attached and no user watching, and the failure modes are all silent: an unarmed app is simply never woken again, and an app that overruns its slice is killed.
What is left here is one HTTP GET, the shared [`ServerNotificationDispatcher`](./Cirruscope/Notifications/ServerNotificationDispatcher.swift) acting on its answer, and one integer for the badge — no icon downloads, no web view, and no contact with `Store` or the account store, which are main-actor-bound while the job runs off the main actor.

Posting needs to know what was posted before, and a process woken in the background starts with nothing in memory, so the one thing it keeps is a record of the notifications already seen: the account they belong to and their numbers, in a small file in the App Group container, never a subject, a message or a link.
It is not in the account store, which the background job deliberately does not touch, and it is not Notification Center itself, because tapping a notification removes it from there without dismissing it on the server, so the next run would post it again.
The record is written before anything is posted, so a run cut short while posting never posts the same notifications twice, and each fetch takes a ticket before it starts, so a background run finishing after the live monitor has already recorded a newer answer cannot overwrite it.
Each notification is posted only while its account is still signed in, and a sign-out that lands while a run is posting is taken back by that run once it has posted, the sign-out having withdrawn everything and erased the record already.

The scope is also what makes the feature verifiable.
`BGTaskScheduler` refuses to schedule anything in the Simulator, so the scheduler itself can only be exercised on a device — but the fetch, the record and what is posted and withdrawn are the very code the live monitor runs in the Simulator, and every decision in between is a value the tests cover without a server.
The cost accepted is that "iOS never ran the task" is not a fixable outcome, only a diagnosable one: whether a request was pending and whether a run started are logged separately, because the difference between those two is the difference between the system's judgement and our bug, and nothing else in the system distinguishes them.

## Why does the iPhone fetch its notifications rather than have them pushed?

Because a push needs a service between the server and Apple that holds a certificate for this app, and the one Nextcloud runs serves Nextcloud's own apps rather than a third-party one.
Running such a service would mean operating infrastructure that sees when each user receives a notification, which the project does not want to do, and the privacy page promises that Cirruscope gets your notifications from your server itself, not through a push service.
So the app carries no push entitlement, and the iPhone hears from the server only while it is in front, through the live monitor, and when the system wakes it for a background refresh.

The cost is that delivery while the app is closed is best effort.
The system wakes the app no sooner than fifteen minutes after the last refresh asked it to, often much later, not at all after the user force-quits the app, and less in Low Power Mode, so a notification can arrive in Notification Center long after the server raised it.
The Mac does not have this problem only because it keeps running with no window open, where its monitor posts what arrives.

## Why does the app remember which notifications it has seen, and why is the first look at an account silent?

Because "new" means "not announced before", and only a record can say that across launches and across the iPhone's background processes.
The record, kept by [`ServerNotificationLedger`](./Cirruscope/Notifications/ServerNotificationLedger.swift), is replaced by every fetch with what that fetch listed rather than added to, so it stays as small as the server's own list and needs no pruning.

The first look at an account posts nothing and only records what it found: everything listed then was already waiting, and announcing all of it at once would bury the user in old news.
That is the first fetch after a sign-in, after a fresh install, after the record could not be read, and the first launch of the Mac after updating to the release that introduced the record, which before it posted the whole queue whenever it started with no web window open.

The server answers with its newest notifications only, so dismissing newer ones lets an older one move back into the answer, where it would look new to a plain comparison with the record.
The server numbers notifications in the order it raises them, so a notification is posted only when its number is above the highest one ever recorded for the account, which also keeps one the server left out of a listing for a while, or the same list returning after an empty answer, from being announced again.
When that rule is wrong a notification goes unannounced rather than many being announced at once, which is the failure the user is far more likely to forgive.

The record names the account by its server and login name, never by the app password and never by the addressee a notification carries, which can differ from the login name; a record made for anybody else counts as none.
Both apps keep it, so the Mac and the iPhone decide what is new the same way.

## Why does Notification Center follow the server's list, and only a list the server actually returned?

Because a notification left in Notification Center after it was dealt with in the web interface, or on another device, is a notification the user has to deal with twice.
Every fetch that returns a list withdraws the delivered notifications that list no longer holds, which also withdraws ones that have fallen out of the newest part of the list the server answers with.
A notification posted for another account is withdrawn whatever the list says, since it does not belong on screen at all once someone else is signed in.

Only a list the server actually returned is followed.
A refused app password, a missing notifications app or an unreachable server withdraws nothing, because none of them says the notifications were dealt with; a sign-out withdraws everything instead, since every notification delivered was about the account being signed out of.
Notifications are grouped by the Nextcloud app that raised them, so a busy conversation does not bury a share.

Dismissing a notification in Notification Center does not dismiss it on the server, because the app has no way yet to tell the server so; it stays recorded and is not posted again.
Notifications delivered by a release that did not yet record their account are still recognized by their identifier, kept while the server lists them and withdrawn once it does not.

## Why does the iPhone watch the server live only while it is in front, and banner nothing then?

Because while the app is in front the web interface is on screen, and it shows the same notifications itself.
The Mac makes the same call: its monitor posts only while no web window is open, since an open window raises the web interface's own notifications.
So the iPhone runs the monitor while the app is active — the same stream the Mac uses, push where the server offers it and polling otherwise — keeping the unread count in the account menu and the icon badge live, and records what arrives as seen without posting it, so the background refresh does not announce it later either.
A notification the background refresh happens to post while the app comes to the front is listed in Notification Center without a banner or a sound.

The monitor is suspended as the app goes to the background, where the system would freeze its connection anyway, and resumed when it returns; the app being active is all it asks, so on an iPad beside another app in Stage Manager what arrives is recorded silently too.
Watching costs the stream asking the server for its capabilities as it connects and every ten minutes while it polls, which is paid only while the app is in front.
The iPhone asks permission for alerts and the badge and not for sounds, since no notification the app posts carries one.

## Why does a tapped notification open only for the account it was posted for?

Because a notification outlives the session it was posted in, and opening it loads its address with the app password of whoever is signed in.
Each notification carries the server and login name of the account it was fetched as, and a tap is resolved by [`ServerNotificationTap`](./Cirruscope/Notifications/ServerNotificationTap.swift) against the account signed in when it arrives: one posted for somebody else opens nothing, and its address is proven again to stay on the signed-in server.
A tap is then opened through `EntityOpening`, the route Spotlight and the Shortcuts app take, which holds it until a window can serve it when the tap launched the app, so both apps open a notification the way they open everything else.

## Why does iOS decide the notifications app is missing from a 404 rather than from the server's capabilities?

Because the capability the Mac reads is not available to ask for at the moment iOS would ask.
macOS validates a *credentialed* server at launch, and `AppDelegate` starts the shared notification monitor only when the resulting `CapabilitySet` contains `Notifications`.
iOS validates an *anonymous* server before Login Flow v2 and discards the result, and Nextcloud only advertises the `notifications` key to authenticated clients — so a check written that way would read false against every server, including working ones.

`Store` does hold a credentialed server that could be asked, so the gate is reachable; it is declined because it would cost a `capabilities()` round trip on every activation and every background wake to answer a question the request being made already answers.
`Server.notifications()` throws `notFound` when the app is absent or disabled, which is the same fact arriving for free, and the Mac relies on it too after a fresh sign-in, which validated anonymously.

While the app is in front, the monitor latches that condition in memory and stops fetching until its stream connects again or it is started again.
The background refresh does not latch it, because a background run may be a fresh process, so a latch held in memory would not reach the next run, and the cost accepted is one wasted request per wake-up on an instance whose notifications app is switched off, forever.
The record of notifications already seen could hold such a flag, but nothing has measured whether one wasted GET a few times an hour is worth a stored flag that can itself go stale when an administrator switches the app back on (see "Why does the iPhone's background refresh post notifications, and keep nothing but a list of numbers?").
It is one cheap GET at most a few times an hour, the badge ends up correct either way, and the 404 is logged so the situation reads as understood rather than as a malfunction.

## Why is Nextcloud's notifications panel revealed by a stylesheet rule rather than by an attribute the app sets?

The iOS stylesheet hides Nextcloud's entire header, and the notifications panel hangs inside it, so opening that panel means letting the header back in — and `display: none` is not something a descendant can opt out of.

The obvious approach is for Swift to set an attribute on `<html>` when it clicks the bell and clear it when the panel closes, which is how the appearance settings already work.
It was rejected.
The panel's open state is something the page answers definitively — it sets a class on the menu and `aria-expanded` on the trigger — so an attribute would be a second source of truth over that same question, and its failure mode is bad: one missed "closed" report leaves a revealed, empty header on screen for the rest of the document's life.
It is also the case an attribute handles worst, since Nextcloud's single-page navigations never replace the document, so a stale attribute outlives the panel it described.
Keying `:has()` on the page's own two signals instead means there is nothing to keep in step and nothing to undo, and the header disappears in the same style recalculation as the panel.

Two smaller choices inside that rule are worth recording.
The header is hidden with `visibility` rather than `display`, because `visibility` is inherited *and* individually reversible by a descendant — so "nothing in the header paints except this one subtree" is one rule about two elements instead of a list of every header child that must stay hidden, a list that would have to track the server's markup as it changes.
And a transparent scrim is added, which Nextcloud itself does not draw: it closes the menu on any pointer event outside it, which is right in a desktop browser where the header remains on screen, but here the header is invisible and the dismissing tap would otherwise also open whatever file or conversation sat under the finger.

The selectors are verified against Nextcloud 34 and 32 and unverified beyond them, which is why the script tries an ordered list of candidates resting on different assumptions and reports which one matched at `.notice`.
That report, not a guess, is how the next server's markup gets established.

## Why does the widget fetch the activity from the server instead of reading what the app already stored?

Because there is nothing to read.
Both apps have the same store, and it holds the account with its theming, server apps, Talk conversations, notes, collectives and collective pages, and the keyboard shortcuts and appearance settings of the device, but none of the activity.
Keeping activity there for the widget to read would also make the widget a second process opening that store, free to race `CirruscopeMigrationPlan` across a schema change, which is one reason the persistence layer sits in `Cirruscope/`, a folder the extension does not compile.

And it would be the wrong source even if the widget could open it safely.
A store is only as current as the last time the app ran, and the whole point of the widget is to be right when the app has not been running at all.
A machine whose owner opened Cirruscope on Friday would show Friday's activity all weekend — which is precisely the state the stale treatment exists to *mark*, not to be the normal case.

So the widget asks the server itself, through `Core/Activity/RecentActivity`, which is the same shared facility any other surface would use.
That is the same shape `UnreadNotifications` already has and for the same reason: one question, one implementation, one closed set of answers, so the foreground app and a process with no store at all cannot reach different conclusions from the same response.

The cost accepted is a network round trip on every refresh, including refreshes where nothing changed.
That is a cheap authenticated GET on a schedule the system already rations, and the alternative was a second process opening the app's store plus a staleness problem the fetch does not have.

## Why does the widget show file changes but no shares?

Because the server offers no filter that admits file changes and shares without admitting more besides, and the widget asks the server which filters exist rather than deciding for itself what an activity is.

Nextcloud's activity API exposes named filters — the activity app's own `all`, `self` and `by`, with `focused` added in Nextcloud 35, and more from the apps that record activities, `files`, `files_favorites` and `files_sharing` among them.
`files` admits file changes and no shares and `files_sharing` shares and no file changes, while every filter that admits both admits more besides: `all` everything, `self` and `by` everything done by the user or by everyone else, and `focused` whatever other people did to the user's own files, to the user directly, or by sharing.
The `files` filter is `FileChanges`, which admits `file_created`, `file_changed`, `file_deleted` and `file_restored` and declares `allowedApps() = ['files']` — so sharing activities, which belong to `files_sharing`, are outside it by construction.
The design that this widget was built from drew a share badge; it cannot be drawn from this filter.

The alternative was `all`, filtering client-side to the types we want.
That was rejected because `all` is genuinely everything the instance's apps publish — calendar events, Talk calls, comments, app-specific events from apps we have never seen — so the widget would be paging through an unbounded and unknowable stream to find the few rows it can draw, with the page size deciding how far back it sees.
Asking for the filter the server itself defines means the server decides what a file change is, and keeps deciding as it changes.

The cost accepted is that a share never appears, and it is recorded here because it will read as an oversight later rather than as a decision.
The palette does not lose the colour: `file_restored` takes the slot the share badge would have had.
Should the scope ever widen, a `shared` case belongs in `ActivityVerb` beside the other four rather than in a view.

## Why does the widget keep its own copy of the last feed?

Because "what we had last time" cannot be state on the timeline provider.
A widget is redrawn by a process that does not outlive the drawing; the next refresh happens somewhere else entirely, with a fresh provider and no memory of the last one.
A property would be empty every time it mattered.

It has to be remembered because of what an unreachable server should look like.
Drawing an empty card says *nothing happened*, which is a different and wrong statement from *this could not be refreshed*.
So a failed refresh keeps the rows it last had, dims them, and dates them — and that needs the rows to still exist.

`Core/Activity/ActivityFeedStore` is therefore a JSON snapshot in the shared App Group container, beside the cached assets.
It does not contradict the decision above about not reading the app's store: this is the widget's own scratch copy of an answer it fetched itself, not domain data another target owns, so nothing migrates and nothing else depends on its shape.
Every sign-out deletes it along with the caches, because its rows name the files and the people of the server signed out of, and a later account whose server cannot be reached must not be shown them.
The widget deletes it as well whenever the Keychain says nobody is signed in or the server rejects the stored app password, and checks again after saving whether the account it fetched for is still there, because a refresh already under way when the app signs out can save its rows after the app cleared them.
That check compares the credentials as well as the server, since signing out and back in to the same server stores new ones under the same address, and when it fails the widget also removes the photographs it fetched for those rows, which can have landed after the app emptied the cache.
The app clears the credentials before the feed, so a late save either lands before the app's own clear or finds the account gone, and it asks WidgetKit to redraw last, so that the widget finds out at once rather than at its next scheduled refresh.
A Keychain the widget cannot read deletes nothing, since it says nothing about whether anybody is signed in.
Nor does an empty one on a Mac whose credentials are still in the file-based Keychain, waiting for the app to move them (see "Why are the credentials in the data-protection Keychain on the Mac as well?").

## Why does a row name neither the verb nor the person?

Because both were already on the row, drawn rather than written.
The badge on the corner of the avatar states what happened, and the avatar states who did it.
A row that also spelled out "changed" and "Anja Kranz" was making the same two statements twice, in the scarcest space on the card.

It did not read as redundant in a mockup, where a row is one line of a drawing with room around it.
It read as redundant immediately on a real Home Screen, where the small card is about half a line wide: the text ran off the edge before reaching the end of itself, so what actually got cut was the folder — the one fact the row alone could state, and the one a person needs to tell `report.pdf` in `Finance/2026` from `report.pdf` in `Design/Archive`.

So every size shows the filename over the folder, with the time trailing it on the medium and large cards, and nothing else.
The cost accepted is that the verb and the actor are legible only if their badge and their face are — which is a real cost in the accented and vibrant rendering modes, where colour is discarded and the badge is distinguished by its glyph alone.
The alternative was to keep saying it twice and lose the folder, and the folder is worth more.

The macOS medium card is laid out like every other size.
It is wider than the phone's at the same family, and spending that room on a right-aligned column for the folder, out from under the filename, read on a real desktop as the one card that had been laid out by somebody else.
So it is the small card's row on a wider card, with the time trailing it, and the folder under the filename where every other size has it.

## Why does a short feed leave the bottom of the card empty instead of spreading out?

Because a widget is glanced at, and a glance is cheapest when nothing has moved since the last one.
Each size divides its feed into a fixed number of slots — three on a small or medium card, ten on a large one — and a row occupies the slot its position in the feed gives it.
A server with two recent changes fills the top two slots and leaves the rest empty, rather than sharing the whole height between two rows that then sit lower, and further apart, than the same two sat an hour ago.

It is the same contract the redacted card already draws.
The placeholder puts a full set of bars in those slots, so when real rows replace them the card changes what it says and not where it says it.

The message states keep their own centring, and that is deliberate rather than an oversight.
A feed is a list, and a list begins at the top; "All quiet" is a statement about the whole card, and centring is what makes it read as one rather than as a first row waiting for a second.

The cost accepted is a card that looks under-filled when the server has been quiet, which is the honest thing for it to look like.
The alternative makes the layout a second, silent report on how much activity there is — and the rows are already that report.

## Why does the widget use the system's colours rather than the design's own?

Because a widget is drawn in more appearances than a design file has.
Beyond light and dark there is Increase Contrast, and the accented and vibrant rendering modes a tinted or clear Home Screen and the Lock Screen impose, where the system discards colour and keeps alpha.
A hex value transcribed from a mockup is correct in one of those and wrong in the rest, silently, in modes that are tedious to go and look at.

`ActivityStyle` therefore holds no colour literal.
The two colours the app actually owns — the accent and the card — are the assets already shipped in `Core/Assets.xcassets`, read by name, so they have one definition rather than two that can drift.
Everything else is the system's: `.primary` through `.quinary` for the text and the redaction bars, and `.green`, `.red` and `.orange` for the badges, which are conventions rather than brand decisions.

That is also why the type takes no `ColorScheme`.
Every value resolves itself against the environment it is drawn in, so there is one style instead of a light one and a dark one, and nothing upstream needs to know which is being drawn.

The cost accepted is that the widget does not match the design's palette exactly — the system's green is cooler than the green that was drawn, its red brighter.
Green, red and orange are also kept out of the avatar fills, because those three mean something specific here and a badge sits on the corner of one of those circles.

## Why must every type but not every property carry a documentation comment?

Because a documentation comment earns its place only when it says something the declaration cannot show: what a symbol is for, or a contract, invariant or constraint the signature does not carry.
The earlier rule gave every property a comment as well, which produced thousands of lines restating the symbol's name or explaining the symbols around it, and those lines drifted out of date the moment a referenced symbol or file moved.
Relations and placement rationale are therefore recorded once, in `AGENTS.md` and this file, rather than copied into each symbol's comment.
The cost accepted is sparser Quick Help on trivial properties and methods.

## Why does Cirruscope ask for a rating only after four days of use, never at launch, and once per version?

Because a rating request that arrives too early or too often costs more good will than the rating is worth.
The system already shows the request at most three times a year, never in a TestFlight build, and not at all for someone who turned in-app ratings off, so the app adds a few rules of its own.
It asks once the app has been used on four separate days, and at most once per version, after which another four days of use have to pass as well.
Days are counted rather than launches, because a Mac app often runs for weeks without being relaunched.

It asks when the app comes back to the front, never on the first activation of a process, the one launch brings, and never right after signing in, because that is when people start something rather than pause, and Apple advises against asking then.
Only the signed-in server on screen counts as use, an open web window on the Mac and a screen that has loaded the server on the iPhone, since that is what the user came for and what the request is shown over.
The count lives in the app's own defaults rather than in the account store, because it describes the app, not the server, and should survive a sign-out.

The app cannot show the request on demand, since the system may decide to show nothing, so a "Rate Cirruscope" item in the Mac's Help menu and the iPhone's account menu opens the App Store's review page instead, for anyone who wants to rate without being asked.
The cost accepted is fewer ratings than asking at every launch would bring.

## Why does Cirruscope replace every file it downloads with a copy of its own?

Because the web view's download process quarantines every file it writes with a record macOS refuses to open, so an app downloaded from Nextcloud would not run at all, where one downloaded in Safari gets only the first-run prompt (issue #149).
The app's sandbox cannot clear that record, but a copy the app writes itself carries only the marker every file a sandboxed app saves has, which macOS does not hold back.
Cirruscope is not a general browser but a client for the server the user explicitly signed in to, so it trusts what that server delivers and replaces every download, not only app bundles.
The cost accepted is that Gatekeeper does not check an executable coming from that server, whether a compromised server delivers it or another person shares it there, as a guest in a public conversation or a federated share can.

## Why does the Mac draw its own find bar while iOS uses the system's?

A `WKWebView` can drive the system's `NSTextFinder` bar, but that bar sits inside the window above the page, and the app wants a floating panel the user can drag off the page; the Mac therefore draws its own bar and drives `WKWebView.find(_:configuration:)` itself, which selects the next match and scrolls it into view (issue #98).
The bar lives in its own floating panel window attached to the web window rather than as an overlay on the page: it is placed at its window's top trailing corner each time it is shown, where it covers the trailing end of the page's header until its title bar drags it elsewhere, and its standard panel shadow comes with it.
Keeping the panel a child window of the web window, so that it moves with it, makes its title-bar drag stutter; that cost is accepted.
On iOS the web view is SwiftUI's `WebView`, which ships the system find navigator as the `findNavigator` modifier, so the iPhone and iPad present that instead of drawing anything of their own, opened from the account menu's Find in Page item and, on iPad, from the menu bar's Find in Page command (⌘F) through a focused scene value naming the window in front.
The two platforms share the find engine, not the interface around it.
The trade-off on the Mac: an unfocused ⌘F in an app without its own search goes straight to the find bar; in an app with one, the first ⌘F opens the app's search — even while a text field in the page has focus — and a ⌘F while focus stays there opens the find bar.

## Why are ⌘K and ⌘F claimed from inside the page?

While a text field in the page has focus, the page's own hotkey handling ignores ⌘K and ⌘F — a keystroke aimed at an editable control is left to the control — and the menu bar claims ⌘F itself, so the unified search did nothing but play the alert sound and a server app's own ⌘F search was skipped (issue #153).
The injected [`SearchShortcuts.js`](./macOS/Scripts/SearchShortcuts.js) therefore claims such keystrokes inside the page — but only those aimed at an editable control that nothing else has already handled — and re-dispatches them on `<body>`, where the page's handlers treat them like a keystroke pressed with nothing focused.
On the Mac, a ⌘F the page declines, or one it handles while leaving focus on the element the key was aimed at — its own search already engaged — is reported through the `findPanel` handler and opens the find bar.
The focus is compared one timer turn after the re-dispatch, which covers pages that focus their search synchronously or in a later microtask; a page that moves focus later than that — a frame callback, an awaited fetch — would get a spurious find bar.
Keystrokes nobody claims are left un-prevented, so they still fall through to the menu bar: a user-assigned server-app shortcut keeps working, and the Edit menu's Find… item still opens the find bar.
Claiming in the page rather than in a window override also covers element fullscreen, where WebKit's own fullscreen window is the key window and its responder chain never reaches the app's `WebViewController`, so no window is offered the key equivalent — the same reason the ⌃⌘S claim lives there; the find bar itself is not shown there, because the panel would float over the fullscreen page.
The script runs in the main frame alone, so embedded documents with their own ⌘F handling keep their keystrokes untouched.
