# Browser form and screenshot QA

A Jido agent fills a local service request form with fields from a
scripted model. Chromium submits the form to a fixture that records the
POST and returns a receipt. The agent stores that receipt in a file Realm.
A second step compares pixels in two Chromium screenshots of the dashboard.

## Expected result

The fixture receives one request and the Realm receipt contains the
submitted name, email, and priority. An incomplete form sends zero
requests and saves no receipt. A background color change in the summary
and a moved button in the actions area change only those two screenshot
regions. An unchanged dashboard produces zero differences.

## Run and verify

Run `mix setup` to install the pinned browser. Open
`/workbench/browser-form-and-visual-qa`, select **Start run**, and select
**Run remaining steps**. The browser runs headless with its sandbox
enabled. The pages and submission endpoint run from fixtures. The
screenshot review is scripted.

```sh
mix test lib/jido_lab/scenarios/agents/browser_form_and_visual_qa
```
