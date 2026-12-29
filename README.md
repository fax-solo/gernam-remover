# Gernam Remover

A Windows tool that finds the **Grenam** ("Gernam") `.exe` virus, quarantines it, and puts your original programs back.

## What the virus does

For a program called `game.exe`, the virus:

1. renames the real program to `ggame.exe` and hides it
2. puts a copy of itself in its place, named `game.exe`

Your real program is usually still there, just hidden with a `g` in front of its name. If an antivirus deletes the infected file, the program looks like it is gone. This tool brings it back.

## How to use it

You need Windows 10 or 11. There is nothing to install.

1. Click **Code > Download ZIP** on this page and extract it.
2. Keep `GernamRemover.bat` and `GernamRemover.ps1` in the same folder.
3. Double-click `GernamRemover.bat` and accept the administrator prompt.
4. Choose an option:

| Option | What it does |
|---|---|
| **1** Scan only | Shows what it finds. Changes nothing. **Start here.** |
| **2** Scan and clean | Stops the virus, backs up the originals, quarantines infected files, restores the originals and scans again. Asks before each step. |
| **3** Restore from a backup zip | Puts programs back from a backup, without the `g`. |
| **4** Back up | Puts all the hidden `g*.exe` originals into one zip. Changes nothing else. |

When it asks what to scan, press Enter for all drives (including USB drives), or type a folder such as `D:\Games`.

### Recommended order

1. **Scan** (1) and read the list.
2. **Back up** (4), if possible to another drive.
3. **Clean** (2). Say no to deleting the hidden `g` copies until you have checked that your programs work.
4. Run a full scan with your antivirus, and scan every USB drive you used.

## What the results mean

| Result | Meaning |
|---|---|
| Infected | Confirmed virus with the original beside it. Can be cleaned. |
| Virus files | The virus, with no usable original beside it. Goes to quarantine. |
| Likely infected | Looks like the virus but is not certain. Check the list before you say yes. |
| Hidden originals | The infected file is already gone. The program can be restored. |
| For you to check | Unclear, for example a game that was updated later. The tool does not touch these. |
| Leftover hidden copies | The program is fine. The hidden copy only uses space. |

Normal programs that start with `g`, such as `git.exe`, are left alone.

## Where files are saved

Everything goes in `GernamRemover-Data`, next to the tool:

- `Backups`: zips of your original programs
- `Quarantine`: infected files, renamed to `.infected` so they cannot run
- `Reports`: a text report of every run

**To undo a quarantined file:** find its old location in `quarantine.csv`, move the file back and remove `.infected` from its name. Only do this if you are sure it is not the virus.

## Command line

```powershell
.\GernamRemover.bat -Mode Scan -Path D:\Games
.\GernamRemover.bat -Mode Backup -BackupTo G:\
.\GernamRemover.bat -Mode Clean -Path D:\Games
.\GernamRemover.bat -Mode Restore -Zip "D:\my backup.zip"
.\GernamRemover.bat -Mode Restore -Zip "D:\my backup.zip" -RestoreTo D:\Restored
```

Command-line runs do not ask for administrator rights. Open the terminal as administrator if you need them.

| Option | Use |
|---|---|
| `-KnownSize 534016,600000` | File sizes to treat as the virus. The default is 534016 bytes. |
| `-SkipSystem` | Do not check AppData, startup entries and the registry |
| `-AssumeYes` | Ask no questions. Only acts on confirmed infections and hidden originals. |
| `-IncludeLikely` | With `-AssumeYes`: also clean likely infections |
| `-RemoveLeftovers` | With `-AssumeYes`: also permanently delete verified hidden copies |
| `-NoBackup` | Clean without making a backup first |

Exit codes: `0` nothing left to do, `1` something was found or left out, `2` an error or a failed file.

## Limits

- It was tested on harmless dummy files that imitate the virus, not on a live virus sample.
- It only looks for Grenam. It does not replace an antivirus.
- If the hidden `g` original was deleted and you have no backup, the program has to be installed again.

## Old scripts

These are the first version of the tool, kept for reference. Use `GernamRemover.bat` instead.

- `code (3).bat` makes a backup zip. **Warning:** it deletes an existing `G_exes_backup.zip` in the current folder before it makes the new one.
- `.exe extractor Gernam.bat` restores from that zip. It can report a file as restored even when the copy failed.

The new tool can read the old backup zips.

## More about the virus

- [Trend Micro: Trojan.Win32.GRENAM.SM](https://trendmicro.com/vinfo/us/threat-encyclopedia/malware/trojan.win32.grenam.sm)
- [Trend Micro: PE_GRENAM.A](https://trendmicro.com/vinfo/se/threat-encyclopedia/malware/pe_grenam.a)
