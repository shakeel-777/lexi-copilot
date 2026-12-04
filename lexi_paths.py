import os
from pathlib import Path


def config_directory():
    base = Path(os.environ.get("XDG_CONFIG_HOME") or ".")
    if not base.is_absolute():
        base = Path.home() / ".config"
    return base / "mochi-copilot"


def config_to_read(config, legacy):
    return config if config.exists() else legacy
