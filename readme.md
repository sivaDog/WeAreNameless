# WeAreNameless

ESO addon that anonymizes other players' names for streaming/recording, in the three places a real name normally shows up:

- Group member frames
- Reticle/target frame (aiming at a player)
- Interact prompt (standing near a player)

## How it works

Wraps the three raw game API functions (`GetUnitName`, `GetUnitDisplayName`, `GetRawUnitName`) that vanilla UI, AUI, Bandits UI, and Lui Extended all resolve to when drawing those three UI elements. Each other player gets a stable pseudonym (`PlayerNNN`) derived from a hash of their account name, so the same person keeps the same fake name for the whole session.

See `eso-dev/_research/notes/name-anonymization-research.md` for how this was derived (source-level compatibility check across the top 4 UI addons).

## Toggle

`/wan` toggles anonymization on/off in-game.

## Dev setup

```
python scripts/deploy.py            # copy into the live AddOns folder for testing
python scripts/deploy.py --dry-run  # preview what would be copied
python scripts/make-zip.py          # build WeAreNameless-<version>.zip for ESOUI/Minion
```
