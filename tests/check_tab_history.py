#!/usr/bin/env python3
"""check test URLs in a copy of the device store without printing browsing data"""

import argparse
from contextlib import closing
from pathlib import Path
import sqlite3


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("database", type=Path)
    parser.add_argument("regular_url")
    parser.add_argument("anonymous_url")
    args = parser.parse_args()
    with closing(sqlite3.connect(args.database.resolve().as_uri() + "?mode=ro", uri=True)) as db:
        for table in ("history", "tabs", "closed"):
            query = "SELECT 1 FROM " + table + " WHERE url = ?"
            if db.execute(query, (args.anonymous_url,)).fetchone():
                raise SystemExit("anonymous URL found in " + table)
            if table != "closed" and not db.execute(query, (args.regular_url,)).fetchone():
                raise SystemExit("regular URL missing from " + table)
    print("regular tab saved, anonymous URL absent from history, tabs and closed")


if __name__ == "__main__":
    main()
