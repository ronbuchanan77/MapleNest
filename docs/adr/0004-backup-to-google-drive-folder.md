# Backups go to the Google Drive folder, unencrypted

MapleNest writes Backups of its plan file into a folder Alex picks, normally the folder the Google Drive desktop app syncs, after each change and once a day, keeping the last 30. It does not sign in to Google or call any Google API, so MapleNest itself still never talks to the internet (ADR 0001). Alex chose not to encrypt Backups: losing a password would make them unreadable, and the convenience outweighs the exposure for him.

## Considered Options

- Google Drive API upload from the app: rejected, needs OAuth setup and network access inside MapleNest.
- Password-encrypted Backups with the key in Keychain: offered, declined by Alex.
