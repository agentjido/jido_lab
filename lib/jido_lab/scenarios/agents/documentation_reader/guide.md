# Rat Stack tool guide for the Lab

This local fixture summarizes the read-only discovery tools in the
[Rat Stack agent guide](https://ratstack.sh/llms.txt).

- `search` looks up documentation by `query`. Set `limit` to control the
  number of matches. [API schema](https://ratstack.sh/openapi.json)
- `read` retrieves the document with the stable `id` from a search result.
  [API schema](https://ratstack.sh/openapi.json)
- `backlinks` finds pages that link to the lore page identified by `slug`.
  [Agent guide](https://ratstack.sh/llms.txt)
- `neighbors` lists nearby lore pages. Set `slug` to the starting page and
  `depth` to 1 for direct neighbors. [Agent guide](https://ratstack.sh/llms.txt)
- `path` connects lore pages. Set `from` and `to` to their lore slugs.
  [Agent guide](https://ratstack.sh/llms.txt)
