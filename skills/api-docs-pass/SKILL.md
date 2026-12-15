---
name: api-docs-pass
description: Improve public API documentation and names in the current diff on explicit invocation.
disable-model-invocation: true
---

# Check API documentation and names

Review the entire current diff once.
Write or improve inline documentation only for the public API.
Use the language's standard documentation style, including godoc for Go.
Prepare the documentation for publication to developers.
Explain the API clearly with accurate, readable, simple text.
Avoid em dashes, frequent semicolons, and jargon.
Do not add comments inside function bodies.

Check every new or changed name, including variables, functions, classes, and other declarations.
Use standard Go naming by default.
For another language in the diff, use that language's naming rules.
Apply the documentation and naming changes across the diff.
