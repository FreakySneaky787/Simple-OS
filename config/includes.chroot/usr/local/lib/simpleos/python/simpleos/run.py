"""Run a program and read its output – never an exception (#198)."""
import subprocess


def run(*args, timeout=15, env=None, input=None):
    """CompletedProcess with text output; a missing program -> code 127, a timeout -> 124, another OSError -> 1.
    Output that is not UTF-8 (a file name from a FAT stick, a tool's odd byte) is read with "�" instead of raising
    UnicodeDecodeError (#265)."""
    try:
        return subprocess.run(list(args), capture_output=True, text=True, errors="replace", timeout=timeout, env=env,
                              input=input)
    except FileNotFoundError:
        return subprocess.CompletedProcess(args, 127, "", f"{args[0]}: not found")
    except subprocess.TimeoutExpired:
        return subprocess.CompletedProcess(args, 124, "", f"{args[0]}: timeout")
    except OSError as err:
        return subprocess.CompletedProcess(args, 1, "", str(err))
