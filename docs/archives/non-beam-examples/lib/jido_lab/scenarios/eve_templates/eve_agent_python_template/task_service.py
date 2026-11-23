"""Local HTTP and SQLite fixture that drops the first create response."""

import json
import socket
import sqlite3
import sys
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer


class TaskHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/tasks":
            rows = self.server.db.execute(
                "SELECT id, title, due_date FROM tasks ORDER BY id"
            )
            self.reply(200, {"tasks": [self.task(row) for row in rows]})
        elif self.path == "/journal":
            self.reply(200, {"creates": self.server.creates})
        else:
            self.reply(404, {"error": "unknown route"})

    def do_POST(self):
        if self.path != "/tasks":
            self.reply(404, {"error": "unknown route"})
            return

        key = self.headers.get("Idempotency-Key")
        if not key:
            self.reply(400, {"error": "idempotency key required"})
            return

        data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        fields = (data["title"], data["due_date"])
        database = self.server.db

        with database:
            insert = database.execute(
                "INSERT INTO tasks (request_key, title, due_date) VALUES (?, ?, ?) "
                "ON CONFLICT(request_key) DO NOTHING",
                (key, *fields),
            )
            created = insert.rowcount == 1
            row = database.execute(
                "SELECT id, title, due_date FROM tasks WHERE request_key = ?", (key,)
            ).fetchone()

        if row[1:] != fields:
            self.reply(409, {"error": "idempotency key already used for different task data"})
            return

        task = self.task(row)
        outcome = "committed_response_dropped" if created else "replayed"
        self.server.creates.append({"key": key, "task_id": task["id"], "outcome": outcome})

        if created:
            self.close_connection = True
            self.connection.shutdown(socket.SHUT_RDWR)
        else:
            self.reply(200, {"task": task, "replayed": True})

    @staticmethod
    def task(row):
        task_id, title, due_date = row
        return {"id": f"task-{task_id}", "title": title, "due_date": due_date}

    def reply(self, status, data):
        body = json.dumps(data).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, _format, *args):
        pass


def main():
    database = sqlite3.connect(":memory:", check_same_thread=False)
    database.execute(
        "CREATE TABLE tasks (id INTEGER PRIMARY KEY, request_key TEXT UNIQUE NOT NULL, "
        "title TEXT NOT NULL, due_date TEXT NOT NULL)"
    )

    with HTTPServer(("127.0.0.1", 0), TaskHandler) as server:
        server.db = database
        server.creates = []
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        print(server.server_port, flush=True)
        try:
            sys.stdin.buffer.read()
        finally:
            server.shutdown()
            worker.join()
            database.close()


if __name__ == "__main__":
    main()
