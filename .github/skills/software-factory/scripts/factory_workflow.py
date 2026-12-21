"""run_workflow entry point for the RealizeAlpha Software Factory.

`run_workflow` executes scripts inside an already-running asyncio event loop
and allows top-level `await`, but plain `import`/CLI execution of
`factory_pipeline.py` cannot contain a top-level `await` (it is a SyntaxError
outside run_workflow). This thin launcher bridges the two: it loads
`factory_pipeline.py` into the workflow globals (so the injected `agent`,
`parallel`, `pipeline`, `phase`, `log` and `args` primitives are visible),
configures it from `args`, and awaits `run_pipeline()` directly.

Usage:
    run_workflow(
        ScriptPath=".github/skills/software-factory/scripts/factory_workflow.py",
        Args={"mode": "autonomous", "stages": "full", "max_iterations": 3},
    )
"""

import os

_PIPELINE_REL = os.path.join(
    ".github", "skills", "software-factory", "scripts", "factory_pipeline.py"
)


def _locate_pipeline():
    candidates = []
    try:
        candidates.append(
            os.path.join(os.path.dirname(os.path.abspath(__file__)), "factory_pipeline.py")
        )
    except NameError:  # __file__ is not defined for inline workflow scripts
        pass
    try:
        candidates.extend(os.path.join(root, _PIPELINE_REL) for root in WORKSPACES)  # noqa: F821
    except NameError:
        pass
    candidates.append(os.path.join(os.getcwd(), _PIPELINE_REL))
    for path in candidates:
        if os.path.isfile(path):
            return path
    raise FileNotFoundError(
        "factory_pipeline.py not found; looked in: " + ", ".join(candidates)
    )


_FACTORY_EMBEDDED = True
_pipeline_path = _locate_pipeline()
with open(_pipeline_path, "r", encoding="utf-8") as _fh:
    exec(compile(_fh.read(), _pipeline_path, "exec"), globals())

configure(_INJECTED_ARGS if _INJECTED_ARGS is not None else {})  # noqa: F821
await run_pipeline()  # noqa: F821
