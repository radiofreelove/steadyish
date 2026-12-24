"""A stand-in for Cloudflare D1: real SQLite behind one JSON line per call.

The tests use it so that every query runs for real. Like the D1 REST API, it
takes text parameters only, which is where careless number comparisons break.
"""

import json
import sqlite3
import sys

db = sqlite3.connect(":memory:", isolation_level=None)
db.row_factory = sqlite3.Row

for line in sys.stdin:
    batch = json.loads(line)
    try:
        results = []
        if len(batch) == 1 and not batch[0].get("params"):
            sql = batch[0]["sql"]
            if sql.count(";") > 1:
                db.executescript(sql)
                results.append([])
            else:
                results.append([dict(r) for r in db.execute(sql).fetchall()])
        else:
            db.execute("BEGIN")
            for item in batch:
                params = item.get("params", [])
                if any(p is not None and not isinstance(p, str) for p in params):
                    raise ValueError("D1 takes text parameters only")
                rows = db.execute(item["sql"], params).fetchall()
                results.append([dict(r) for r in rows])
            db.execute("COMMIT")
        reply = {"results": results}
    except Exception as error:  # noqa: BLE001
        if db.in_transaction:
            db.execute("ROLLBACK")
        reply = {"error": str(error)}
    print(json.dumps(reply), flush=True)
