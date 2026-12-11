# NotchHub

A free, open-source macOS menu-bar utility that turns the MacBook notch into a Dynamic Island-style control strip.

- **Volume and brightness HUD**: replaces Apple's overlay with a pop-up that drops down from the notch, using Apple's 16-step scale (16 squares, with quarter steps on Shift+Option).
- **Live activity in the closed notch**: album art and animated audio bars beside the notch while something plays, and a countdown while a timer runs.
- **Pop-ups** for charging and low battery (20% and 10%), headphones connecting, Caps Lock and keyboard-language changes.
- **AI alerts**: a pop-up when Claude Code, Codex or another AI tool needs your input or finishes a task, and when ChatGPT, Claude, Gemini or another chatbot finishes answering in a tab or app you aren't looking at. Click it to jump to that app or tab.
- **Hover panel**: now playing (Music, Spotify, and YouTube, Netflix and other streaming sites in Safari, Chrome, Arc, Brave or Edge) with a progress bar you can drag to seek and a favourite button for Music; click the artwork or title to bring that tab or app forward. Plus an audio output picker, and Timer, Keep Awake and Do Not Disturb buttons. Volume shows only in its pop-up, when you press the volume keys.
- **Timer**: set hours, minutes and seconds on Clock-style wheels. While it runs, an orange ring counts down in the panel, with Pause and Resume, and the time left sits beside the closed notch. When it ends, an alarm rings until you click Stop or Repeat (or for two minutes); pick its sound in Settings.
- **File shelf**: drag files onto the notch to park them, then drag them back out to drop them anywhere.
- **Works without a notch**: shows a small pill at the top of the main display, either alongside the notch when you use an external monitor or on its own on Macs without one.
- Hides while a full-screen app covers the screen.

Requires macOS 14 or later, on Apple silicon or Intel. No third-party dependencies.

## Download and install

1. Download **NotchHub-x.y.z.zip** from the [latest release](https://github.com/ruhaanvaid/notchhub/releases/latest).
2. Unzip it and drag **NotchHub.app** into your **Applications** folder.
3. Open NotchHub. The first time, macOS says it can't verify the app. NotchHub is free and isn't notarized by Apple, which needs a paid developer account. To allow it:
   - Click **Done** (or **OK**) on the warning.
   - Open **System Settings › Privacy & Security** and scroll down to **Security**.
   - Next to "NotchHub was blocked…", click **Open Anyway**, confirm with Touch ID or your password, then click **Open**.

   You only need to do this once. If you're comfortable with Terminal, this does the same thing:

   ```sh
   xattr -dr com.apple.quarantine /Applications/NotchHub.app
   ```

4. NotchHub has no Dock icon. Look for it in the menu bar, and hover the notch (or the small pill at the top of your main display) to open the panel.
5. To replace Apple's volume and brightness overlay, NotchHub asks for one permission. Click **Open Settings** in its welcome window and switch NotchHub on, under **Accessibility** (macOS 14–26) or **Device Control and Data Access** (macOS 27 and later). The Caps Lock pop-up and alerts from AI chat apps use it too; everything else works without it.
6. Optional: set up the [Do Not Disturb shortcuts](#do-not-disturb-setup), and turn on **Launch at login** in Settings.

**Updating:** NotchHub checks GitHub once a day and shows a dot on its menu-bar icon when a new version is out. Choose **Update Available › Install and Relaunch** (or **Check for Updates…** any time): it downloads the update, checks it's signed by the same developer, replaces itself in place and reopens. Your settings, shelf and permissions carry over. (In-place updates start with 0.5.0; on older versions, replace the app by hand once.) Automatic checks can be turned off in Settings › Updates.

## Build from source

You need Xcode (with command-line tools) and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
```

Then, from the repository root:

```sh
make run       # generate the project, build Debug, and launch it
make build     # build only
make install   # build Release and copy it to /Applications (best for Launch at Login)
make dist      # universal Release build zipped into build/dist/ for a GitHub release
make clean     # remove build output and the generated project
```

Build output goes to `build/xcode.noindex`. The `.noindex` suffix keeps development copies out of Spotlight and Launchpad, so only the installed NotchHub shows up.

The Xcode project is generated from `project.yml` and is not checked in. To work in Xcode, run `xcodegen generate` and open `NotchHub.xcodeproj`.

### Signing

No paid developer account is needed. By default the app is signed ad-hoc ("Sign to Run Locally"). That works, but every rebuild changes the code signature, so macOS forgets the Accessibility permission after each build.

For a permission that survives rebuilds, use a stable signing identity:

1. Create a self-signed certificate called **NotchHub Local Signing** in Keychain Access: **Keychain Access › Certificate Assistant › Create a Certificate…**, with Identity Type *Self-Signed Root* and Certificate Type *Code Signing*. It does not need to be trusted.
2. Let `codesign` use the key without a prompt (it asks for your login password):

   ```sh
   security set-key-partition-list -S apple-tool:,apple:,codesign: -s \
     -l "NotchHub Local Signing" ~/Library/Keychains/login.keychain-db
   ```

3. Copy `Config/Signing.local.xcconfig.example` to `Config/Signing.local.xcconfig` (git ignores it) and uncomment the `CODE_SIGN_IDENTITY` line.

You can also use a free Apple ID "Personal Team" instead; see the example file.

## Permissions

| Permission | Needed for | Where to grant it |
|---|---|---|
| Accessibility | Catching the volume and brightness keys so Apple's overlay doesn't appear; noticing Caps Lock; seeing when the ChatGPT, Claude, Perplexity or Copilot app finishes answering | System Settings › Privacy & Security › **Accessibility** (macOS 14–26) or **Device Control and Data Access** (macOS 27+) |
| Automation (Music, Spotify, your browser) | Showing and controlling what's playing, bringing its tab or app forward, and noticing when an AI chat in a browser tab finishes answering | macOS asks the first time; change it later under Privacy & Security › Automation |

NotchHub opens an onboarding window on first launch, and **Permissions…** in the menu-bar icon reopens it. Everything except the HUD replacement, the Caps Lock pop-up and AI chat-app alerts works without Accessibility.

NotchHub only swallows a key when it can fully handle it. If your output has no software volume (some HDMI and DisplayPort devices), or brightness can't be controlled, the key goes to macOS untouched. Option+Volume (open Sound settings) and other modifier combinations always pass through. Shift+Option gives fine 1/64 steps, as in macOS.

**If the permission doesn't take:** an old entry may be pinned to a previous signature. Remove it:

```sh
tccutil reset Accessibility com.notchhub.app
```

Then grant it again from the onboarding window.

**If nothing appears at all:** check Screen Time. Under Downtime or App Limits, macOS hides the windows of apps that aren't allowed. Add NotchHub to System Settings › Screen Time › **Always Allowed**.

## Video and music in your browser

NotchHub finds media tabs in Safari, Chrome, Arc, Brave and Edge: YouTube, YouTube Music, Netflix, Prime Video, Disney+, Hulu, Max, Apple TV+, Twitch, Vimeo, Crunchyroll, Spotify and SoundCloud. (Firefox can't be scripted this way.) It shows the title, plus the thumbnail for YouTube, and knows when the browser is playing from the power assertion browsers hold during playback. No extra permission is needed beyond letting NotchHub control the browser.

For artwork, video sites show their official icon, fetched from the site itself (like a browser's tab icon) and cached for 30 days. Music in a browser (YouTube Music, Spotify, SoundCloud) shows its album cover, looked up by song title and artist with Apple's public iTunes Search; only the title and artist are sent.

When several media tabs are open, NotchHub assumes the playing one is the active tab of your front window. To see exactly which tab is playing and control it from the notch, turn on **Allow JavaScript from Apple Events** in your browser:

- **Chrome, Arc, Brave, Edge:** View › Developer › Allow JavaScript from Apple Events
- **Safari:** Settings › Advanced › Show features for web developers, then Develop › Allow JavaScript from Apple Events

This option lets any app you've allowed to control that browser run scripts in its pages, so only turn it on if you're comfortable with that. NotchHub only runs short scripts on the media tabs listed above, to read the title and play state and press play, pause or next, and on the AI chat sites listed under [AI alerts](#ai-alerts), to check whether the chat's Stop button is showing. You can turn browser detection off in Settings › Panel, and chat alerts off in Settings › AI Alerts.

Clicking the artwork or title in the now-playing row brings the playing tab forward (selecting it and raising its window), or opens Music or Spotify. This only needs the Automation permission, not JavaScript from Apple Events.

## AI alerts

NotchHub shows a two-line pop-up (the tool, the project or chat, and a **Needs you**, **Done** or **Error** badge) when an AI tool needs you or finishes. Clicking it brings that app or tab forward. Alerts come from two places: hooks in AI coding tools, and a watcher for AI chats. Turn them on or off in Settings › AI Alerts.

### Coding tools (hooks)

AI coding tools can tell NotchHub when they need you or finish, through their hooks. NotchHub ships a small helper for this:

```
/bin/sh /Applications/NotchHub.app/Contents/Resources/notchhub-alert SOURCE EVENT [PAYLOAD]
```

`SOURCE` is the tool's name (it picks the icon). `EVENT` is `needs-input`, `done`, `error` or `info`. An optional JSON payload (Claude Code's or Codex's hook data) adds the message and project name. The helper only opens a `notchhub://` link in the background; nothing is sent anywhere.

- **Claude Code:** Settings › AI Alerts › **Connect Claude Code** adds a Notification hook ("needs your input") and a Stop hook ("finished") to `~/.claude/settings.json`, keeping everything else and saving a backup next to it. It applies to new Claude Code sessions. **Disconnect** removes only NotchHub's hooks.
- **Codex CLI:** in `~/.codex/config.toml`, set `notify = ["/bin/sh", "/Applications/NotchHub.app/Contents/Resources/notchhub-alert", "Codex", "done"]`.
- **Anything else** with hooks or a "run a command when done" option can call the helper the same way.

### AI chats

NotchHub notices when a chatbot finishes answering and shows a **Done** alert, but only when you aren't looking at that chat:

- **In the browser** (Chrome, Safari, Arc, Brave or Edge, with **Allow JavaScript from Apple Events** on; see [Video and music in your browser](#video-and-music-in-your-browser)): ChatGPT, Claude, Gemini, AI Studio, Perplexity, Grok, Copilot, DeepSeek, Le Chat, Meta AI, Poe, Qwen, Kimi, HuggingChat and T3 Chat.
- **In their Mac apps** (with Accessibility): ChatGPT, Claude, Perplexity and Copilot.

Chatbots show a Stop button while they write; when it goes away, the answer is done. NotchHub checks every two seconds whether that button is showing: with a short page script in browser tabs, and through Accessibility in the apps, which it searches only while you're using them, shortly after, and while they're answering, and only in the visible part of the window. It reads nothing from the conversation except the tab's title, which becomes the alert's second line, and nothing is sent anywhere. If one finished turn arrives from both Claude Code's hooks and the watcher, it's shown once. Turn it off with **Alert when an AI chat finishes answering** in Settings › AI Alerts.

## Do Not Disturb setup

macOS has no public API for Focus, so NotchHub runs two Shortcuts that you create once:

1. Open **Shortcuts** and create a new shortcut.
2. Add the **Set Focus** action and set it to turn **Do Not Disturb** **On**, "Until Turned Off".
3. Name it exactly **NotchHub Focus On**.
4. Create a second shortcut that turns Do Not Disturb **Off**, named exactly **NotchHub Focus Off**.

Settings › Do Not Disturb Setup shows whether both were found. NotchHub can't read the current Focus state, so the button shows what NotchHub last set. If you change Focus elsewhere, tap the button twice to resync.

## Settings

Open them from the menu-bar icon › **Settings…**:

- **General:** launch at login, the main-display pill, and hiding during full-screen apps
- **Updates:** automatic daily checks, or check now
- **Notch Activities:** what's playing in the closed notch; pop-ups for charging and low battery, headphones and speakers, and Caps Lock and keyboard language; the Timer button and its alarm sound
- **AI Alerts:** on or off, a sound when a tool needs input, chat alerts, Connect Claude Code, and a test alert
- **Volume & Brightness:** replace the volume and/or brightness overlay, and how long the pop-up stays up (0.5–5 s)
- **Panel:** show or hide now playing (and browser media), the output picker, Keep Awake, Do Not Disturb, and the file shelf

## How it works

- **Notch panel**: a borderless, non-activating `NSPanel` above the menu bar. It never takes focus. It ignores the mouse except inside the visible shape, so menu-bar items next to the notch stay clickable. Geometry comes from `NSScreen.safeAreaInsets` and the auxiliary top areas.
- **HUD**: an active `CGEventTap` on `NSSystemDefined` events (subtype 8). Volume is set through CoreAudio on the default output device. Brightness uses the private DisplayServices framework, loaded with `dlopen` behind a protocol, with a pass-through fallback.
- **Now playing**: AppleScript to Music and Spotify, driven by their playback notifications. YouTube is found by listing browser tabs; with JavaScript from Apple Events on, a page script reads `navigator.mediaSession` and the `<video>` element. Scripts run on a background queue, and polling happens only while the panel is open or something is playing. MediaRemote isn't used.
- **Timer**: a countdown kept by `TimerService`, shown as a ring in the panel and in the closed notch's wings. The alarm repeats the chosen macOS alert sound until Stop or Repeat, or for two minutes, and its pop-up comes back after other pop-ups until then.
- **AI alerts**: the bundled `notchhub-alert` helper opens a `notchhub://alert?…` link that NotchHub handles; `AIChatWatcher` polls chat tabs and apps for a Stop button every two seconds.
- **Keep Awake**: an `IOPMAssertion` that prevents display sleep. A cyan dot beside the notch shows while it's on.
- **Shelf**: stores bookmarks, not copies, in `~/Library/Application Support/NotchHub/shelf.json`. Moved files are followed; deleted or trashed ones are dropped.

### Design snapshots

`Tools/snapshots.sh [output-dir]` renders the panel, the HUD in its different states, and the Settings window to PNGs with sample data. Use it to review UI changes without driving the real app.

## Website

The NotchHub website, [notchhub-one.vercel.app](https://notchhub-one.vercel.app), is built from [`website/`](website/). See [website/README.md](website/README.md) for running, editing and deploying it.

## License

MIT. See [LICENSE](LICENSE).
