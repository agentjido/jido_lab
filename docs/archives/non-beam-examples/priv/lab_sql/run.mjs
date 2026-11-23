import { createHash } from "node:crypto";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";

const request = JSON.parse(process.argv[2]);

async function digest(path) {
  return createHash("sha256").update(await readFile(path)).digest("hex");
}

async function runDuckDB({ seed, queries, write_probe }) {
  const { DuckDBInstance } = await import("@duckdb/node-api");
  const directory = await mkdtemp(join(tmpdir(), "lab-duckdb-"));
  const path = join(directory, "fixture.duckdb");
  const options = { threads: "1", enable_external_access: "false" };

  async function open(accessMode, run) {
    const database = await DuckDBInstance.create(path, { ...options, access_mode: accessMode });
    let connection;
    try {
      connection = await database.connect();
      return await run(connection);
    } finally {
      connection?.closeSync();
      database.closeSync();
    }
  }

  try {
    await open("READ_WRITE", async (connection) => {
      await connection.run(seed);
    });
    const before = await digest(path);

    const result = await open("READ_ONLY", async (connection) => {
      const results = Object.create(null);
      for (const { id, sql } of queries) {
        const reply = await connection.runAndReadAll(sql);
        results[id] = reply.getRowObjectsJS();
      }

      let writeRejected = false;
      try {
        await connection.run(write_probe);
      } catch (error) {
        if (!/read.only/i.test(error.message)) throw error;
        writeRejected = true;
      }
      return { results, write_rejected: writeRejected };
    });

    return { ...result, unchanged: before === await digest(path) };
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
}

async function runPostgres({ seed, queries, write_probe }) {
  const { PGlite } = await import("@electric-sql/pglite");
  const db = new PGlite();

  try {
    await db.exec(seed);
    await db.exec("BEGIN TRANSACTION READ ONLY");
    const results = Object.create(null);
    for (const { id, sql } of queries) {
      const reply = await db.query(sql);
      results[id] = reply.rows;
    }

    let writeRejected = false;
    try {
      await db.query(write_probe);
    } catch (error) {
      if (error.code !== "25006") throw error;
      writeRejected = true;
    }
    await db.exec("ROLLBACK");
    return { results, write_rejected: writeRejected };
  } finally {
    await db.close();
  }
}

try {
  const result = await (request.engine === "duckdb" ? runDuckDB(request) : runPostgres(request));
  process.stdout.write(JSON.stringify(result, (_key, value) =>
    typeof value === "bigint" ? Number(value) : value
  ));
} catch (error) {
  process.stderr.write(`${error.message}\n`);
  process.exitCode = 1;
}
