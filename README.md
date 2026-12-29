# Gernam Remover

A Windows tool that finds the **Grenam** ("Gernam") `.exe` virus, quarantines it, and puts your original programs back.

## What the virus does

For a program called `game.exe`, the virus:

1. renames the real program to `ggame.exe` and hides it
2. puts a copy of itself in its place, named `game.exe`

Your real program is usually still there, just hidden with a `g` in front of its name. If an antivirus deletes the infected file, the program looks like it is gone. This tool brings it back.

## How to use it

You need Windows 10 or 11. Nothing is installed, and there is no `.exe` that the virus could infect.

1. Open **PowerShell** (press Start, type `powershell`, press Enter).
2. Paste this line and press Enter:

```powershell
irm https://raw.githubusercontent.com/fax-solo/gernam-remover/main/run.ps1 | iex
```

3. Accept the administrator prompt. The window opens.

The command downloads the tool to `GernamRemover` in your user folder and opens it. Use the same command every time; it also gets the newest version. You can read [run.ps1](run.ps1) first to see exactly what it does.

**Without the command:** click **Code > Download ZIP**, extract it and double-click `GernamRemover.bat`.

### The four steps

| Step | What it does |
|---|---|
| **1 Scan** | Shows what it finds. Changes nothing. |
| **2 Back up originals** | Puts all the hidden `g*.exe` originals into one zip. Changes nothing else. |
| **3 Remove infected** | Stops the virus and moves **all** infected files to quarantine. Then waits and checks that the virus does not come back. |
| **4 Restore from backup** | Puts the programs back, without the `g`. |

**Do all 4 steps** runs them in this order and asks before it changes anything.

The order matters: nothing is restored until every infected file is gone. If the virus is still active, the tool stops and restores nothing, because the programs would only be infected again. In that case restart the PC (Safe Mode is best) and start again with step 1.

Use **Where to look** to choose all drives (including USB drives), one drive or one folder. If you can, save the backup on another drive.

At the end, the tool can delete the hidden `g` copies to free space. Say no until you have checked that your programs work. Also run a full scan with your antivirus, and scan every USB drive you used.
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

For advanced use, from the folder with the scripts. `-Mode Menu` shows a text menu instead of the window. `-Mode Clean` does all four steps.

```powershell
.\GernamRemover.bat -Mode Scan -Path D:\Games
.\GernamRemover.bat -Mode Backup -BackupTo G:\
.\GernamRemover.bat -Mode Remove -Path D:\Games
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

## More about the virus

- [Trend Micro: Trojan.Win32.GRENAM.SM](https://trendmicro.com/vinfo/us/threat-encyclopedia/malware/trojan.win32.grenam.sm)
- [Trend Micro: PE_GRENAM.A](https://trendmicro.com/vinfo/se/threat-encyclopedia/malware/pe_grenam.a)
