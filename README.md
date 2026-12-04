# Recursive Folder Browsing for djay Pro

A recursive folder browser workaround for Algoriddim djay Pro on macOS. It builds a parallel music library using symbolic links, without copying or modifying the original audio files.

## Features

- Recursive browsing at every folder depth.
- Preserves the original folder hierarchy.
- Creates a sibling ` - RECURSIVE` folder for each source directory.
- Handles duplicate filenames with numbered suffixes.
- Synchronizes additions, moves, renames and deletions every 60 seconds using a per-user launch agent.
- No administrator privileges or third-party dependencies required on macOS versions with system Perl and JSON::PP.

## Example

```text
DJAY_VIRTUAL/
├── Music/
│   ├── Pop/
│   │   ├── 90s/
│   │   └── 90s - RECURSIVE/
│   ├── Pop - RECURSIVE/
│   ├── Rock/
│   └── Rock - RECURSIVE/
└── Music - RECURSIVE/
```

Each recursive folder contains links to all supported audio files in the corresponding source directory and its descendants.

## Installation

Download `recursive-folder-browsing.command`, open Terminal in the download directory and run:

```sh
chmod +x recursive-folder-browsing.command
./recursive-folder-browsing.command
```

Enter the absolute source and destination paths without quotes, or press Enter to accept `~/Music` and `~/DJAY_VIRTUAL`. The destination's parent must already exist. Choose a new destination if an existing directory is not managed by this script. Add the generated destination to **My Files** in djay Pro.

## Management

```sh
# Synchronize immediately
./recursive-folder-browsing.command --sync

# Stop automatic synchronization and remove the launch agent
./recursive-folder-browsing.command --stop

# Check the service
launchctl print "gui/$(id -u)/com.djay.virtual"

# Check storage usage (default destination)
du -sh "$HOME/DJAY_VIRTUAL"
```

Run the installer again to enable automatic synchronization. Stopping the service does not delete the virtual library or original music.

## Uninstallation

```sh
./recursive-folder-browsing.command --uninstall
```

Review the configured source and destination paths and confirm with `y` (the default is No). The command stops and removes the launch agent, removes source-pointing symbolic links and empty virtual folders, and removes the installed synchronization script and configuration. Original audio files are never removed. Regular files and unrelated symbolic links in the destination are preserved; the destination and its ownership marker remain if other items are present. The downloaded installer is not removed.

The command supports installations with the JSON configuration used by this installer, including custom destinations. It refuses to guess the destination of older installations without that configuration. Remove the virtual folder from djay Pro's My Files manually if it remains listed.

## Notes and limitations

- One source/destination configuration per macOS user. This installer uses the same launch agent label as the earlier Spanish version. Use `--stop` on the earlier installer before migrating if necessary. Use a fresh destination if the earlier version's ownership marker is incompatible.
- The suffix ` - RECURSIVE` is reserved. Hidden files and directories and source symbolic links are skipped.
- Supported extensions: MP3, WAV, FLAC, AIF, AIFF, M4A, AAC, ALAC, OGG, OPUS and MP4. Actual playback support depends on djay Pro.
- Keep the destination dedicated to generated links. Do not store personal files there. Stale source-pointing symbolic links may be removed during synchronization.
- The entire source tree is scanned each minute. Large libraries may require a longer interval. Links consume filesystem metadata space, and individual tracks may have several links.
- If the source directory is unavailable or scanning emits errors, synchronization aborts before stale-link cleanup. An external drive should be mounted at the same path when available. macOS privacy permissions may need to be granted for protected locations.
- Shell and Perl syntax were checked outside macOS. The English installer has not been end-to-end tested on macOS.

This is an unofficial community utility and is not affiliated with Algoriddim.
