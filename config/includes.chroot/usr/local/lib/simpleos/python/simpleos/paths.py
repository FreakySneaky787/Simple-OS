"""The person's Simple OS settings folder (#198): $XDG_CONFIG_HOME/simpleos, else ~/.config/simpleos."""
import os
from pathlib import Path


def config_dir(home=None):
    """home: a test home folder – then XDG_CONFIG_HOME does not count"""
    if home is None and os.environ.get("XDG_CONFIG_HOME"):
        return Path(os.environ["XDG_CONFIG_HOME"]) / "simpleos"
    return Path(home or Path.home()) / ".config/simpleos"


def wizard_done(home=None):
    """Marks that the Setup Wizard has run (written by the wizard; read by What's New and home-folders)"""
    return config_dir(home) / "wizard-done"
