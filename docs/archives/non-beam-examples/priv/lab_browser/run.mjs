import { createHash } from "node:crypto";
import { fileURLToPath } from "node:url";
import { PNG } from "pngjs";

process.env.PLAYWRIGHT_BROWSERS_PATH ??= fileURLToPath(new URL("./browsers", import.meta.url));

const { chromium } = await import("playwright");
const fixtureURL = "https://workbench-fixture.test";

async function runForm(page, { html, fields }) {
  const requests = [];
  const records = [];

  await page.route("**/*", async (route) => {
    const request = route.request();
    if (request.url() === `${fixtureURL}/request` && request.method() === "GET") {
      return route.fulfill({ contentType: "text/html", body: html });
    }
    if (request.url() === `${fixtureURL}/submit` && request.method() === "POST") {
      const values = Object.fromEntries(new URLSearchParams(request.postData()));
      requests.push(values);
      if (!values.name?.trim() || !values.email || !["standard", "urgent"].includes(values.priority)) {
        return route.fulfill({ status: 422, json: { error: "incomplete request" } });
      }

      const record = { id: "REQ-001", name: values.name, email: values.email, priority: values.priority };
      records.push(record);
      return route.fulfill({ status: 201, json: record });
    }
    return route.abort();
  });

  await page.goto(`${fixtureURL}/request`);
  await page.getByLabel("Name").fill(fields.name);
  if (fields.email !== null) await page.getByLabel("Email").fill(fields.email);
  await page.getByLabel("Priority").selectOption(fields.priority);

  const submit = page.getByRole("button", { name: "Submit request" });
  const invalidEmail = await page.getByLabel("Email").evaluate((input) => !input.validity.valid);

  if (invalidEmail) {
    await submit.click();
    const stillInvalid = await page.getByLabel("Email").evaluate((input) => !input.validity.valid);
    return { requests, records, validation_blocked: stillInvalid, receipt: null };
  }

  const [response] = await Promise.all([
    page.waitForResponse((response) => response.url() === `${fixtureURL}/submit`),
    submit.click()
  ]);
  if (response.status() !== 201) throw new Error(`Fixture form returned ${response.status()}`);
  return { requests, records, validation_blocked: false, receipt: await response.json() };
}

async function compareScreenshots(page, { html, changed }) {
  await page.route("**/*", (route) => route.abort());
  await page.setContent(html);
  const names = ["header", "summary", "actions"];
  const regions = await Promise.all(names.map(async (name) => {
    const { x, y, width, height } = await page.locator(`#${name}`).boundingBox();
    return { name, x, y, width, height };
  }));
  const before = await page.screenshot({ animations: "disabled" });
  if (changed) {
    await page.addStyleTag({ content: "#summary { background: #e0e7ff; } #actions button { margin-left: 16px; }" });
  }
  const after = await page.screenshot({ animations: "disabled" });
  const original = PNG.sync.read(before);
  const candidate = PNG.sync.read(after);

  function countChangedPixels({ x, y, width, height }) {
    let count = 0;
    for (let row = Math.floor(y); row < Math.ceil(y + height); row++) {
      for (let col = Math.floor(x); col < Math.ceil(x + width); col++) {
        const offset = (row * original.width + col) * 4;
        if (original.data.readUInt32BE(offset) !== candidate.data.readUInt32BE(offset)) count++;
      }
    }
    return count;
  }

  const digest = (buffer) => createHash("sha256").update(buffer).digest("hex");
  const differences = regions.map((region) => ({
    name: region.name,
    changed_pixels: countChangedPixels(region)
  }));
  const total = countChangedPixels({ x: 0, y: 0, width: original.width, height: original.height });
  const inside = differences.reduce((sum, region) => sum + region.changed_pixels, 0);

  return {
    dimensions: [original.width, original.height],
    before: digest(before),
    after: digest(after),
    regions: [...differences, { name: "outside", changed_pixels: total - inside }]
  };
}

try {
  const request = JSON.parse(process.argv[2]);
  const browser = await chromium.launch({ headless: true, chromiumSandbox: true, timeout: 10000 });
  try {
    const context = await browser.newContext({
      viewport: { width: 640, height: 400 },
      deviceScaleFactor: 1,
      serviceWorkers: "block",
      acceptDownloads: false
    });
    const page = await context.newPage();
    page.setDefaultTimeout(3000);
    const result = request.mode === "form"
      ? await runForm(page, request)
      : await compareScreenshots(page, request);
    process.stdout.write(JSON.stringify(result));
  } finally {
    await browser.close();
  }
} catch (error) {
  process.stderr.write(`${error.message}\n`);
  process.exitCode = 1;
}
