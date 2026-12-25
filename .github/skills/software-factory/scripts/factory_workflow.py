"""
Async entrypoint for Antigravity's `run_workflow` tool.

`run_workflow` executes scripts inside an already-running asyncio event loop,
where `asyncio.run()` raises RuntimeError. This thin wrapper loads
`factory_pipeline.py` without invoking its synchronous `main()`, configures it
with the injected `args` dict, and awaits `run_pipeline()` natively.

For standalone CLI / CI execution, invoke `factory_pipeline.py` directly.
"""

import os

_scripts_dir = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.path.abspath(".github/skills/software-factory/scripts")
_pipeline_path = os.path.join(_scripts_dir, "factory_pipeline.py")

with open(_pipeline_path, "r", encoding="utf-8") as _f:
    _source = _f.read()

_ns = dict(globals())
# Suppress auto-execution of `main()` inside exec() so we can await
# `run_pipeline()` directly inside run_workflow's active asyncio event loop.
_ns["__name__"] = "factory_pipeline"
_ns.pop("args", None)
exec(compile(_source, _pipeline_path, "exec"), _ns)

_ns["configure"](dict(args))  # noqa: F821 - injected by run_workflow
await _ns["run_pipeline"]()  # noqa: F704 - executed under PyCF_ALLOW_TOP_LEVEL_AWAIT
