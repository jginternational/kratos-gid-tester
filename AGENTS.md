# AGENTS.md

Guidance for AI coding agents (and humans) working on **kratos-gid-tester**, the integration test suite of the Kratos ↔ GiD problemtype ([GiDInterface](https://github.com/KratosMultiphysics/GiDInterface), `kratos.gid/`).
For how to run it, see [README.md](./README.md).

## What this repo is

A project for the GiD **tester** (`scripts/tester.tcl`, a Tcl app run by GiD with `-tclsh`). Each test case runs a GiD batch file (`.bch`) that loads the `kratos` problemtype, builds one of its examples, meshes it, writes the Kratos input files and, for `*_calculate` cases, runs Kratos. The case then passes or fails according to Tcl checks on the files produced.

There are no unit tests: everything runs inside GiD.

## Layout

| Path | Purpose |
|---|---|
| `xmls/tester_cases.xml` | Case catalogue: one `<case>` per test (id, batch, name, tags, checks). |
| `batchs/<App>/*.bch` | GiD batch files, one per case. |
| `scripts/runAllCases.js` | Entry point (`npm start`): launches GiD + tester (`CASES`/`TAGS`/`MAXPROCESS` env vars), writes `output/summary.md`, exit code 1 if any case failed. |
| `scripts/docker-entrypoint.sh` | Image entry point: copies a problemtype mounted at `/src/kratos.gid`, then runs `runAllCases.js`. |
| `scripts/tester.tcl`, `scripts/xunit_log.tcl` | GiD tester and its xunit reporter. Third-party (GiD team) — do not modify. |
| `scripts/run_tests.sh` | Alternative Linux runner (writes `/test-reports/logs.xml`). |
| `scripts/dockerlauncher.bat` | Replaces `kratos.gid/exec/pip_gids_python.unix.bat` inside Docker. |
| `scripts/install-kratos.sh` | Docker build: clones GiDInterface `master` into `/gid/problemtypes/kratos.gid` (default problemtype of the image). |
| `project/kratos x64.tester/config/` | Tester preferences: `preferences.xml` (local, Windows paths), `preferences_docker.xml` (copied over it in Docker). |
| `project/kratos x64.tester/logfiles/` | Runtime logs (`tester.log`), wiped on every run. |
| `output/` | xunit results (ignored). |
| `Dockerfile`, `deploy.bat` | Image `fjgarate/kratos-tester` used by the GiDInterface CI. |

## Anatomy of a case

A batch file (`batchs/Fluid/fluid_2d_cylinderinflow_calculate.bch`):

```
*****tcl file delete -force "[tester::get_tmp_folder]/<name>.gid"
MEscape Data Defaults ProblemType kratos escape
*****tcl Kratos::Quicktest <App> <2D|3D> ::<App>::examples::<Example>::Init
*****tcl MeshGenerationOKDo DefaultSize
MEscape Files SaveAs "[tester::get_tmp_folder]/<name>" escape
MEscape Utilities Calculate escape escape escape      ;# only *_calculate
Mescape Files Save
*****tcl after 10000 {PWKillProc current yes}         ;# only *_calculate
*****tcl WaitUntilAllProcessTerminate                 ;# only *_calculate
```

Its entry in `xmls/tester_cases.xml`:

```xml
<case id="<32 hex chars, unique>" branch_require="developer">
  <batch>batchs/<App>/<name>.bch</batch>
  <help>...</help>
  <name><name></name>
  <owner>...</owner>
  <tags><App> <2D|3D> Production</tags>
  <check>
    <check-1>[file size "[tester::get_tmp_folder]/<name>.gid/<name>.mdpa"]&gt;N</check-1>
    <!-- *_calculate also: .err size < 1 and .post.lst size > 0 -->
  </check>
</case>
```

Conventions:
- Case name = batch file name = model name: `<app>_<2d|3d>_<example>_<write|calculate>`.
- `*_write` only writes the input files; `*_calculate` also runs Kratos.
- `Kratos::Quicktest` (defined in GiDInterface `kratos.gid`) is the bridge into the problemtype: it activates the app and dimension and calls the example's `Init`. Renaming an example proc in GiDInterface breaks its case here.
- The `id` is the uppercase **MD5 of the `<batch>` path** (e.g. `md5("batchs/Fluid/fluid_2d_cylinderinflow_write.bch")`). The tester computes it that way, so any other value is ignored and the case cannot be found by its xml id. `runAllCases.js` warns about mismatches.
- Cases with `fail_accepted="1"` are skipped by `tester::run_all` (`filter_fail_accepted`), so CI never runs them. Run them explicitly with `CASES=...`. Newer ones say why in `<help>` (`Known failure: ...`); remove the attribute when the cause is fixed. See "Known failures" below.
- Examples with quadratic elements (e.g. `LidDrivenCavity`, P2P1) need `*****tcl GiD_Set Model(QuadraticType) 1` before meshing. Without it the problemtype cancels the mesh.
- Escape `<`/`>` in checks as `&lt;`/`&gt;`.
- Checks are only file-size thresholds today. Prefer adding a check on content (e.g. a `grep` of the `.mdpa` or `ProjectParameters.json`) when a fix needs to be pinned down.

### Adding a case
1. Copy a `.bch` of the same kind (`_write` or `_calculate`) and adapt app, dimension, example proc and names.
2. Add the `<case>` to `xmls/tester_cases.xml` with the app tag and `id` = uppercase MD5 of the batch path (`python -c "import hashlib;print(hashlib.md5(b'batchs/<App>/<name>.bch').hexdigest().upper())"`).
3. If it introduces a new app tag, add it to `filter_tags_value` in both `project/kratos x64.tester/config/preferences*.xml`.
4. Run it locally (see README) before committing.

## Coverage (as of 2026-12)

Covered apps: Fluid, EmbeddedFluid, FSI, ConvectionDiffusion, Buoyancy, ConjugateHeatTransfer, Structural, Dam, MPM, PotentialFluid, DEM, CDEM, SwimmingDEM/FluidDEM, PfemFluid, CompressibleFluid, ShallowWater. With `_write` cases only: FreeSurface, GeoMechanics, PfemMelting. Only with `fail_accepted` cases: PfemThermic, DEMPFEM.

Not covered: StenosisWizard, Stent, MdpaGenerator (they have no examples) and the ShallowWater `Waves` example (unfinished, its script is not in `app.json`).

### Known failures (`fail_accepted`)

There are two kinds. Do not treat the first one as a bug of the problemtype.

**Kratos application not in pip.** `pip install KratosMultiphysics[all]` (Docker and CI) does not install every application, so these can only calculate with a compiled Kratos:

| Kratos application missing in pip | Apps | Cases |
|---|---|---|
| `CompressiblePotentialFlowApplication` | PotentialFluid | `potentialfluid_*_calculate`: `fail_accepted` |
| `PfemFluidDynamicsApplication` | PfemFluid, PfemThermic, DEMPFEM (also needs `SwimmingDEMApplication`) | `pfemfluid_*_calculate` only check the files written; the other two have no `_calculate` |
| `FreeSurfaceApplication` | FreeSurface | no `_calculate` |
| `PfemMeltingApplication` | PfemMelting | no `_calculate` |

`_write` cases do not run Kratos, so a missing application never explains a `_write` failure.

**Real failures** (the application is installed, or Kratos is not run):

| Cases | Cause |
|---|---|
| `pfemthermic_2d_*_write` (6), `dempfem_3d_innersphere_write` | GiDInterface master; fixed in its branch `fix/audit-bugs`. Enable them when it is merged. |
| `conjugateheattransfer_2d_heatedsquare_calculate` | The example applies `Outlet`, a line condition, to a point, so its geometry is missing in the mdpa. Fixed in the GiDInterface branch `fix/example-calculations`. Enable it when it is merged. |
| `mpm_2d_cantileverbeam_calculate` | Typo in the example: `OutputControlType` is `wtep`. Fixed in the GiDInterface branch `fix/example-calculations`. Enable it when it is merged. |
| `mpm_2d_staticcantileverbeam_calculate` | `VELOCITY` is written as output of a Static analysis, and Kratos only has it in the dynamic solvers. Fixed in the GiDInterface branch `fix/example-calculations`. Enable it when it is merged. |
| `geomechanics_2d_simple_calculate` | The multistage `ProjectParameters.json` does not match `MainKratos.py` (it reads `stages.<stage>.analysis_stage`, written inside `stage_settings`) nor Kratos 10.4.3 (the `staged_geo_mechanics_analysis` module and the orchestrator name do not exist, and the solver settings are the Structural ones). |
| `structural_{2d,3d}_trusscantilever_write` | Bug of GiD, not of the problemtype: it crashes at random when it meshes lines of a group in parallel. Seen in GiD 17.1 to 17.5 (the image has 17.2.0-IR), not in 18.0 and 18.2. With `OMP_THREAD_LIMIT=1` it does not crash in Linux. |

`embeddedfluid_3d_cylinderinflow_{write,calculate}` and `mpm_2d_fallingsandball_calculate` are also `fail_accepted`, but they passed when run on their own in 2026-11.

Only the default launch mode (GiD's own python) is exercised. In Docker, `pip_gids_python.unix.bat` is replaced by `scripts/dockerlauncher.bat`, so the problemtype's own Linux launch scripts are never run.

Batch files present but not registered in `tester_cases.xml`: `FSI/fsi_3d_mok_{write,calculate}.bch` (writing takes about 100 s).

## Versioning

The Kratos version must match the one in GiDInterface (`kratos.gid/kratos.xml`). Here it appears in:
- `Dockerfile` — `pip install KratosMultiphysics[all]==<version>`
- `deploy.bat` — `set version=` (image and git tag)

## Rules

- Do not edit `scripts/tester.tcl` or `scripts/xunit_log.tcl` (vendored from GiD).
- Do not commit machine-specific changes to `project/kratos x64.tester/config/preferences.xml`, `last_results.txt`, `digest_results.txt`, `tree_open.txt` or `logfiles/`.
- `*.sh` and `scripts/dockerlauncher.bat` run in Linux and must keep **LF** line endings.
- `deploy.bat` force-pushes tags and pushes Docker images: do not run it unless asked.
- Without GiD you can only review batch/XML syntax. Say so when reporting instead of claiming a case passes.
- Verify GiDInterface changes in Docker (`docker run ... -v <GiDInterface>/kratos.gid:/src/kratos.gid:ro`), which is what CI runs. Local Windows GiD gives different meshes and some cases only fail there.
- Use `MAXPROCESS=1` for a baseline: `_calculate` batches kill Kratos after 10 s (`after 10000 {PWKillProc current yes}`), so parallel runs fail randomly.
- Read `output/summary.md` first when a case fails: it has the Tcl error, failed checks, produced files and `.err`/`.info` tails.
