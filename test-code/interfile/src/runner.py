# SPDX-License-Identifier: MIT
# Taint sink for tests/data/interfile/rules.yml. Not meant to be run.
import os

from prompt import read_command


def run():
    os.system(read_command())
