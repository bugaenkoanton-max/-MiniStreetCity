"""Compatibility entry point for build 71's documented G-Class check."""
from pathlib import Path
import sys
from check_street_car import inspect

if __name__ == '__main__':
    inspect(Path(sys.argv[1]))
