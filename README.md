<p align="center"><img src="images/banner.jpg" width="1280" alt="ZARC AI Bridge: connects Claude to Revit, Rhino, Grasshopper, AutoCAD, SketchUp and Navisworks"></p>

# ZARC AI Bridge

The Bridge connects Claude to the design applications on your PC. Ask in plain words: it reads the
model, tries the change, then makes it. One file installs it for all of them. Free, no licence key.

**[Download for Windows](https://github.com/ZARC-AI/bridge/releases/latest)** ·
[Install guide](https://zarcai.tech/bridge/) ·
[Versions](CHANGELOG.md) ·
[Give feedback](https://zarcai.tech/feedback/)

| Application | Versions | Ask, for example |
|---|---|---|
| Autodesk Revit | 2025, 2026, 2027 | Find every door narrower than 900 mm. |
| Rhino | 8 | Make me an aperture facade, 48 by 28 metres. |
| Grasshopper | in Rhino 8 | Rebuild that facade as a definition I can edit. |
| Autodesk AutoCAD | 2027 | Move that wall by 600 and measure the rooms again. |
| SketchUp | 2024 and later, tested in 2026 | Place the furniture from this schedule in the lounge. |
| Autodesk Navisworks | 2027 | Group the clashes on level 3 and show me the worst. |

## Install

1. Open the `.mcpb` file in [Claude Desktop](https://claude.com/download): Settings, Extensions,
   Advanced settings, Install Extension.
2. Restart your design software. The Bridge has added its plug-in to each application it found.
3. Ask Claude: "What can ZARC AI work with on this PC?"

It runs on Windows 10 and 11, 64-bit. The [install guide](https://zarcai.tech/bridge/) covers the
security prompts, Claude Code, notes for IT and how to remove it.

## Before it changes a model

Scripts can be tried as a dry run that is rolled back, and each change a script keeps is one undo
step. Claude does not save your file unless you ask. Claude can be wrong: check the result, and work
on a copy of any model that matters.

## Download record

GitHub counts how often each version is downloaded, but shows only the running total. That total is
read several times a day, and what is new is written to
[records/downloads.csv](records/downloads.csv), so the record also shows the day. It is a number only:
GitHub does not say who downloaded. It includes repeated downloads and some made by automated
programs. Days are in UTC. A new download is dated halfway between the reading that found it and the
one before, so one made near midnight can land on the day before or after. Counting began on the
first day in that file. Downloads made before that, from the website since 27 December 2026, were not
counted.

## Feedback and help

Tell us how it goes at [zarcai.tech/feedback](https://zarcai.tech/feedback/). For help, write to
[info@zarcai.tech](mailto:info@zarcai.tech). To report a security problem, see [SECURITY.md](SECURITY.md).

## Licence and privacy

Free to use, for your own work and for paid work, under the [licence agreement](https://zarcai.tech/licence/).
The Bridge sends nothing to ZARC AI. What Claude reads from your model goes to Anthropic under your
own Claude account; [privacy](https://zarcai.tech/privacy/) says more. This repository holds the
releases, the version history and the download record. The source code is not published.

ZARC AI Bridge is an independent product, not made or endorsed by Anthropic, Autodesk, Robert McNeel
& Associates or Trimble; their product names are their trademarks.
