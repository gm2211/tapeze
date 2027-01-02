Tapeze store screenshot raws, v3 (2026-12-10)
Device: iPhone 17 Pro Max simulator, iOS 26.5, 1320x2868 portrait (10 is 2868x1320 landscape).
Build: origin/main 73152a5 (1.1.7, build 117 in project), Debug, with the DEBUG-only
harness in scripts/demo/store-shot-harness-v3.patch (launch args --store-theme, --store-font,
--store-text, --store-layer, --store-trail, --store-split, --store-shot).
Status bar overridden to 9:41, full battery, 4 bars, 3 wifi bars.

The real keyboard could not be shown inside Messages (see below), so every keyboard
shot uses the app's own live keyboard preview, pinned at the bottom of the app's
settings page. Theme ids: Tapeze = tapeze, Ember = monokai, Graphite = darcula.

01-messages-light.png   App preview, light mode, Tapeze theme, Rounded font, text "Hey! Are we still on for tonight?". NOT in Messages (fallback).
02-trail.png            App preview, light, Tapeze theme, Rounded. Capital loop drawn around "t", trail visible.
03-dictation.png        NOT CAPTURED. The dictation bar lives only in the keyboard extension, which could not be shown in a host app.
04-tool-column.png      The "Left column" settings sheet (undo, redo, paste, copy, pinned / most-used emoji). The column itself is also on the left of every preview shot.
05-numbers.png          App preview, light, Tapeze theme, Rounded, numbers/symbols layer, text "Meet at 9:41".
06-dark-ember.png       App preview, dark mode, Ember theme, Rounded, text "On my way".
07-graphite.png         App preview, light mode, Graphite theme, Avenir font, text "See you soon".
08-fonts.png            Settings scrolled to the Font picker, Serif selected; the preview keyboard below uses Serif. Tapeze theme, light.
09-layout-editor.png    Layout editor sheet (Letters layer, centre key "o" focused). Tapeze theme, light.
10-split-landscape.png  Landscape, split keyboard forced on, Ember theme, Rounded, app preview, text "Hello from both thumbs". Tool column sits between the halves.
11-app-settings.png     Main settings page, light mode, Tapeze theme, Rounded, text "Hello".
