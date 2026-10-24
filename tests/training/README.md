# Isolated training contract tests

This directory deliberately uses fixture classes named like production classes.
`.gdignore` is required: the real game must never register these fixtures in its
project-wide script class cache. Do not remove it or copy the fixtures into the
production project.

Run `python3 tests/training/run_tactics_isolated.py --help` for the dedicated
runner. It copies only the explicitly selected scripts and scenes to a temporary
project (not this `.gdignore`) and validates the helper and adapter contracts.
These tests do not replace full-project import, compilation, or live training
acceptance.
