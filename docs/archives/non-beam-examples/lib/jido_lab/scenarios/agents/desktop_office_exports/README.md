# Desktop office exports

A standalone Jido agent enters quantities and a formula through a local
Electron window. It also uses the window's style and reference controls to
format a handoff. A separate reader opens each file after the editor saves it.

## Expected result

- `stock.xlsx` contains the Stock sheet with 7 units of Paper and 12 of Pens.
  It stores `SUM(B2:B3)` in B4 and stores 19 as the calculated value.
- `handoff.docx` contains a Heading 1, a Heading 2, and a linked policy
  reference. The link points to the expected fixture URL.
- The grader rejects a workbook with a shorter formula range. It also rejects
  a document with a missing heading style and a different link.

## Run and verify

Run `mix setup` to install the desktop runtime. On Linux, use a desktop session
or run the Lab server and tests under Xvfb. Open `/workbench/desktop-office-exports`,
select **Start run**, and select **Run remaining steps**.

The editor runs in a hidden Electron window and saves each file in a temporary
directory. The scenario inspects the XLSX and DOCX parts and removes the
temporary files. The sandboxed editor loads local files and makes no network
requests. A scripted model reviews the saved structure after the grader passes.

```sh
mix test lib/jido_lab/scenarios/agents/desktop_office_exports
```
