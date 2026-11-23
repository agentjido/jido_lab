import { existsSync } from "node:fs";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { _electron as electron } from "playwright";

const source = fileURLToPath(new URL("./office_editor.cjs", import.meta.url));
const installation = new URL("./node_modules/electron/", import.meta.url);

async function executablePath() {
  const path = new URL("path.txt", installation);
  if (existsSync(path)) {
    const executable = new URL(`dist/${(await readFile(path, "utf8")).trim()}`, installation);
    if (existsSync(executable)) return fileURLToPath(executable);
  }
  throw new Error("Run mix setup to install the Lab desktop runtime.");
}

async function enterWorkbook(window, fields) {
  await window.getByLabel("Paper").fill(String(fields.paper));
  await window.getByLabel("Pens").fill(String(fields.pens));
  await window.getByLabel("Total formula").fill(fields.formula);
  await window.getByRole("button", { name: "Save workbook" }).click();
  return "stock.xlsx";
}

async function formatDocument(window, fields) {
  await window.getByLabel("Title text").fill(fields.title);
  await window.getByLabel("Title style").selectOption(fields.title_style);
  await window.getByLabel("Section text").fill(fields.section);
  await window.getByLabel("Section style").selectOption(fields.section_style);
  await window.getByLabel("Reference text").fill(fields.link_text);
  await window.getByLabel("Reference URL").fill(fields.link_url);
  await window.getByRole("button", { name: "Export document" }).click();
  return "handoff.docx";
}

async function run({ mode, fields }, directory) {
  const app = await electron.launch({
    executablePath: await executablePath(),
    args: [source],
    chromiumSandbox: true,
    timeout: 10000,
    env: { ...process.env, JIDO_LAB_DESKTOP_MODE: mode, JIDO_LAB_DESKTOP_OUTPUT: directory }
  });
  try {
    const window = await app.firstWindow({ timeout: 5000 });
    window.setDefaultTimeout(3000);
    const filename = mode === "workbook" ? await enterWorkbook(window, fields) : await formatDocument(window, fields);
    await window.getByRole("status").getByText(`Saved ${filename}`, { exact: true }).waitFor();
    const saved = await readFile(join(directory, filename));
    return { filename, archive: saved.toString("base64") };
  } finally {
    await app.close();
  }
}

try {
  const directory = await mkdtemp(join(tmpdir(), "jido-lab-desktop-"));
  try {
    const result = await run(JSON.parse(process.argv[2]), directory);
    process.stdout.write(JSON.stringify(result));
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
} catch (error) {
  process.stderr.write(`${error.message}\n`);
  process.exitCode = 1;
}
