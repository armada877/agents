---
name: simplify-diff
description: Simplify the current diff on explicit invocation.
disable-model-invocation: true
---

# Simplify the diff

Reduce total code in the current diff in one pass.
Preserve required behavior.

- Remove checks when earlier code already guarantees the condition.
- Remove checks when later code produces an acceptable error without them.
- Reduce functions that support more cases than the work needs.
- Remove small helpers that have only one use when direct code is simpler.
- Remove tests that repeat other tests or provide too little value.

List the cuts you made.
If no useful cuts exist, say so.
