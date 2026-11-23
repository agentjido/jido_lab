const { app, BrowserWindow, ipcMain } = require("electron");
const ExcelJS = require("exceljs");
const { Document, ExternalHyperlink, HeadingLevel, Packer, Paragraph, TextRun } = require("docx");
const { writeFile } = require("node:fs/promises");
const { join } = require("node:path");
const { pathToFileURL } = require("node:url");

const directory = process.env.JIDO_LAB_DESKTOP_OUTPUT;
const mode = process.env.JIDO_LAB_DESKTOP_MODE;
const page = join(__dirname, "office_editor.html");
const pageURL = new URL(pathToFileURL(page));
pageURL.searchParams.set("mode", mode);
const headings = { H1: HeadingLevel.HEADING_1, H2: HeadingLevel.HEADING_2 };

async function saveWorkbook({ first, second, formula }) {
  const values = [Number(first), Number(second)];
  const range = /^=SUM\(B([23]):B([23])\)$/.exec(formula);
  if (!first || !second || !values.every(Number.isSafeInteger) || !range || range[1] > range[2]) {
    throw new Error("Enter both quantities and a SUM range in column B.");
  }

  const book = new ExcelJS.Workbook();
  const stock = book.addWorksheet("Stock");
  const result = values.slice(Number(range[1]) - 2, Number(range[2]) - 1)
    .reduce((sum, value) => sum + value, 0);
  stock.addRows([["Item", "Count"], ["Paper", values[0]], ["Pens", values[1]], ["Total"]]);
  stock.getCell("B4").value = { formula: formula.slice(1), result };
  await book.xlsx.writeFile(join(directory, "stock.xlsx"));
  return "stock.xlsx";
}

async function saveDocument({ title, titleStyle, section, sectionStyle, linkText, linkURL }) {
  if (!title || !section || !linkText || new URL(linkURL).protocol !== "https:") {
    throw new Error("Enter two headings and an HTTPS reference.");
  }

  const document = new Document({ sections: [{ children: [
    new Paragraph({ text: title, heading: headings[titleStyle] }),
    new Paragraph({ text: section, heading: headings[sectionStyle] }),
    new Paragraph({ children: [
      new ExternalHyperlink({ link: linkURL, children: [new TextRun({ text: linkText, style: "Hyperlink" })] })
    ] })
  ] }] });
  await writeFile(join(directory, "handoff.docx"), await Packer.toBuffer(document));
  return "handoff.docx";
}

app.setPath("userData", join(directory, "profile"));

app.whenReady().then(async () => {
  if (process.platform === "darwin") app.setActivationPolicy("accessory");

  ipcMain.handle("save-office-file", (event, fields) => {
    if (event.senderFrame?.url !== pageURL.href) throw new Error("Unexpected editor window");
    return mode === "workbook" ? saveWorkbook(fields) : saveDocument(fields);
  });

  const window = new BrowserWindow({
    show: false,
    width: 700,
    height: 560,
    webPreferences: { preload: join(__dirname, "office_preload.cjs"), sandbox: true }
  });
  window.webContents.on("will-navigate", (event) => event.preventDefault());
  window.webContents.setWindowOpenHandler(() => ({ action: "deny" }));
  await window.loadURL(pageURL.href);
});

app.on("window-all-closed", () => app.quit());
