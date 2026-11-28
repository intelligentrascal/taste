---
status: accepted
---

# A Swift app with a web view, a loopback add-on and Taste's own capture

The first Mac app is a Swift package. AppKit gives the window, menus, file drops and the pasteboard. The interface is HTML, CSS and JavaScript in a WKWebView, served through a private `taste://` scheme. The other candidate was a cross-platform shell with its own runtime. Taste starts on this Mac only, though, and a Swift package builds with the Command Line Tools alone, with no added toolchain or runtime. The Workshop look was approved as a browser preview, so a web view can show it exactly, while native code keeps the files, captures and sharing.

Saving from a browser uses one add-on codebase for Arc, Chrome, Brave and Firefox. The add-on posts to Taste on `127.0.0.1:47811`, and Taste answers only browser-add-on origins there. The add-on sends the link first, so a failed picture never loses it. A pasted link is captured by Taste itself in a hidden web view that runs the same page functions (`extension/probe.js`). Each of those functions is sent alone into the page, so none may call another.

A page asset is previewed by Taste fetching that one asset itself, and only for assets the saved page listed. When that fetch fails, the preview is cut from the whole-page picture at the place the page drew the asset.

## Consequences

- The library is plain files that any tool can read. A reference's folder is the unit of backup, export and sharing.
- An add-on installed from a folder works in Chromium browsers. Firefox keeps an unsigned add-on only until it quits, so a lasting Firefox install needs a signed build.
- The loopback port is reachable by local programs, so it accepts no request without a browser-add-on origin, and the check-only routes exist only when `TASTE_DEV=1`.
