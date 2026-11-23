import { readFile, writeFile } from "node:fs/promises";
import { createRequire } from "node:module";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const [input, output, runtime] = process.argv.slice(2);
const require = createRequire(join(runtime, "package.json"));
const { parse, View } = await import(pathToFileURL(require.resolve("vega")));
const observations = JSON.parse(await readFile(input, "utf8"));

const spec = {
  description: "Mean ticket wait by workflow",
  width: 312,
  height: 116,
  padding: 12,
  title: { text: "Mean ticket wait by workflow", anchor: "start", fontSize: 16 },
  data: [{
    name: "observations",
    values: observations,
    transform: [{ type: "aggregate", groupby: ["workflow"], fields: ["minutes"], ops: ["mean"], as: ["mean"] }]
  }],
  scales: [
    { name: "time", type: "linear", domain: [0, 24], range: "width", nice: false },
    { name: "workflow", type: "band", domain: ["Current", "Pilot"], range: "height", padding: 0.35 }
  ],
  axes: [
    { orient: "left", scale: "workflow", tickSize: 0, domain: false, labelPadding: 8 },
    { orient: "bottom", scale: "time", title: "Minutes", values: [0, 6, 12, 18, 24] }
  ],
  marks: [
    {
      name: "workflow-bars",
      type: "rect",
      from: { data: "observations" },
      encode: { enter: {
        x: { scale: "time", value: 0 },
        x2: { scale: "time", field: "mean" },
        y: { scale: "workflow", field: "workflow" },
        height: { scale: "workflow", band: 1 },
        fill: { signal: "datum.workflow === 'Pilot' ? '#116b70' : '#416280'" },
        description: { signal: "datum.workflow + ' ' + datum.mean + ' minutes'" }
      } }
    },
    {
      type: "text",
      from: { data: "observations" },
      encode: { enter: {
        x: { scale: "time", field: "mean", offset: 6 },
        y: { scale: "workflow", field: "workflow", band: 0.5 },
        baseline: { value: "middle" },
        fontSize: { value: 12 },
        fill: { value: "#152f41" },
        text: { field: "mean" }
      } }
    }
  ]
};

const view = new View(parse(spec), { renderer: "none" });
try {
  await writeFile(output, await view.toSVG(), { flag: "wx" });
} finally {
  view.finalize();
}
