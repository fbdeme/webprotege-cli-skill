---
name: webprotege-cli
description: "Drive a self-hosted WebProtégé (2019 monolithic image, 4.0.0-beta-3) from the command line / from agents, and edit OWL ontologies safely. Two halves: `wp` (Node + Playwright headless browser — signup/login/list/create-from-file/export/apply-edits) because the 2019 image has NO REST API (everything is GWT-RPC + CHAP behind the app's own JS), and `onto` (Python rdflib+owlready2 — structured, validated delta edits: add class/property/individual/annotation/disjoint/characteristic/inverse, remove, validate --reason, SPARQL query, and `diff` a structural round-trip differential) that REFUSES to reference undeclared entities (anti-hallucination) and preserves the ontology IRI. The intended loop is hybrid: keep a canonical ontology file in git, edit it with `onto`, and `wp apply-edits` it back into the live project. The WebProtégé boundary is lossy by design (it silently mangles `@`-literals and drops RDF reification), so verify any round-trip with `onto diff`. Triggers on: drive/control WebProtégé from CLI or agent, create/list/export a WebProtégé project programmatically, upload an OWL/RDF file to WebProtégé, apply external edits / push ontology changes to WebProtégé, edit an ontology without LLM hallucination, add OWL axioms (disjointWith / AllDisjointClasses / functional / inverse / symmetric / transitive) to an ontology, validate/reason over an ontology, run SPARQL on a .ttl, verify a round-trip / detect silent ontology data loss with onto diff, WebProtégé 조종/자동화, 온톨로지 안전 편집(할루시네이션 없이), 공리 추가, 라운드트립 손실 검증(onto diff), WebProtégé 프로젝트 생성/목록/내보내기, apply-edits."
metadata:
  version: "1.1"
  status: active
---

# webprotege-cli — drive WebProtégé and edit ontologies safely from the CLI

Two tools that compose into one workflow:

- **`wp`** (Node + Playwright) — controls a live, self-hosted WebProtégé through a headless
  browser: `signup`, `login`, `projects`, `create` (from an OWL/RDF file), `export`, and
  `apply-edits` (push an externally-edited ontology back as a new revision).
- **`onto`** (Python, rdflib + owlready2) — a structured ontology **edit engine**: each command
  applies exactly one typed, checked delta, **refuses to reference entities that don't exist**,
  preserves the ontology IRI, re-parses after every change, and can run a reasoner.

> **Companion:** [`webprotege-selfhost`](https://github.com/fbdeme/webprotege-selfhost) stands up
> the instance this skill talks to (Docker + the two MongoDB seeds the 2019 image needs). Use
> that first if you don't already have a reachable WebProtégé.

## When to use
- You want an **agent / script** to create, list, or export WebProtégé projects instead of
  clicking the web UI.
- You want to **edit an ontology safely** — add classes/properties/individuals/axioms — without
  letting an LLM rewrite raw Turtle (which invents IRIs, drops triples, breaks syntax).
- You want to **push edits into a live WebProtégé project** so a human can review/browse them.
- You want a quick **consistency / SPARQL** check over a `.ttl`/`.owl` file.

## Why a browser, not HTTP
The 2019 image (`protegeproject/webprotege:latest`, the only published tag) has **no REST API**.
Everything goes through one GWT-RPC servlet (`/webprotege/dispatchservice`); auth is a **CHAP**
handshake; payloads use dozens of custom GWT serializers. Hand-rolling that wire protocol is a
large, brittle surface, so `wp` lets the app's own JavaScript do the protocol work and drives it
with Playwright. Because you pin the image, the selectors stay valid.

## Setup
```bash
# one-shot bootstrap (clone + npm + playwright + python venv); prints the WP_CLI export to use
bash /path/to/this-skill/scripts/setup.sh ~/webprotege-cli
export WP_CLI=~/webprotege-cli
```
If you already have a checkout of the repo, skip the clone and point `WP_CLI` at it. Manual
setup if you prefer:
```bash
cd "$WP_CLI"
npm install && npx playwright install chromium      # Node side
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt   # Python side (rdflib + owlready2)
```
`validate --reason` additionally needs **Java** on PATH (owlready2 bundles HermiT).

## Configure (env or flags)
| env | flag | default |
|---|---|---|
| `WP_URL` | `--url` | `http://localhost:5000` |
| `WP_USER` | `--user` | — |
| `WP_PASS` | `--pass` | — |
| `WP_EMAIL` | `--email` (signup) | — |
| `WP_STATE` | `--state` | — (a file to cache the logged-in session across calls) |

```bash
export WP_URL=http://localhost:5000 WP_USER=alice WP_PASS='…' WP_STATE=~/.wp-session.json
```

## `wp` — control the live instance (run with `node "$WP_CLI/src/cli.js" …`)
```bash
wp signup --email alice@example.org          # create an account (one-time; no email is sent)
wp login                                      # sign in (caches session if --state given)
wp projects [--json]                          # list projects
wp create my-kb -f ontology.owl [-d "desc"] [-l en]    # create a project from a file
wp export my-kb -F Turtle -o my-kb.ttl.zip    # formats: RDF/XML | Turtle | OWL/XML | Manchester OWL Syntax | Functional OWL Syntax
wp apply-edits my-kb -f edited.ttl -m "msg"   # push an edited ontology back as a diff/new revision
```
`export` returns a **ZIP** containing the serialized file. `apply-edits` drives WebProtégé's
*Apply External Edits* (a 2-dialog upload→merge flow, handled internally) and commits the diff as
one new revision.

## `onto` — structured, validated edits (run with `"$WP_CLI/.venv/bin/python" "$WP_CLI/onto.py" …`)
```bash
onto info        FILE
onto add-class   FILE --iri :Pump  --label "Pump" [--comment "…"] [--parent :Device] [--create-missing]
onto add-subclass FILE --child :Pump --parent :Device
onto add-objprop FILE --iri :drives --domain :Pump --range :Device [--label "…"]
onto add-dataprop FILE --iri :rpm   --domain :Pump --range xsd:integer
onto add-individual FILE --iri :p1  --type :Pump
onto add-annotation FILE --entity :Pump --prop rdfs:comment --text "…" [--lang en]
onto add-disjoint  FILE --classes :Pump :Valve [:Tank …]       # 2 -> disjointWith ; 3+ -> AllDisjointClasses
onto add-characteristic FILE --prop :drives --type functional  # functional|inverse-functional|transitive|symmetric|asymmetric|reflexive|irreflexive
onto add-inverse   FILE --prop :drives --inverse :drivenBy
onto remove        FILE --iri :Pump            # remove the entity + every triple mentioning it
onto remove-subclass FILE --child :Pump --parent :Device
onto validate      FILE [--reason]             # parse + structural checks (+ reasoner consistency)
onto query         FILE "SELECT … WHERE { … }" [--json]
onto diff          FILE OTHER                  # structural round-trip diff: what OTHER loses/adds vs FILE (exit 1 on loss)
```
IRIs accept full `http(s)://…`, prefixed names bound in the file (`rdfs:comment`, `ex:Foo`), or
`:Name` / `Name` against the default namespace. Every `add-*` that references another entity
**fails (exit 1, nothing written)** if that entity isn't declared — declare it first (or use
`--create-missing` where offered). This is the anti-hallucination guarantee.

## The hybrid loop (recommended)
```bash
# F is your CANONICAL ontology file, kept in git — the source of truth.
onto add-class      "$F" --iri :Pump --label "Pump" --parent :Device
onto add-disjoint   "$F" --classes :Pump :Valve :Tank
onto validate       "$F" --reason          # parse + structural + reasoner
wp   apply-edits     my-kb -f "$F" -m "add Pump, mark Pump/Valve/Tank disjoint"
```
Edit the file you control, validate, then **push** to WebProtégé for viewing/collaboration.

## Verify a round-trip (`onto diff`)
The WebProtégé boundary is **lossy by design** (RDF↔OWL is not 1:1) and the losses are *silent* —
the export still parses and the counts look healthy. Never trust it on counts alone; diff it:
```bash
wp export my-kb -F Turtle -o rt.zip && unzip -o rt.zip -d rt
onto diff "$F" "$(find rt -name '*.ttl')"   # exit 1 + report if WebProtégé dropped anything
```
`onto diff` compares bnode-free triples exactly, blank-node structures (reification/lists/
restrictions) by per-predicate count, and explicitly flags dropped RDF reification. This is what
makes the two known-lossy cases (below) impossible to miss — and guards *unknown* losses too.

## Gotchas (hard-won — see the repo's `docs/` for evidence)
| symptom / rule | detail |
|---|---|
| **Keep a canonical file as the source of truth; don't edit a fresh `wp export`** | WebProtégé's export mangles any literal containing `@` (e.g. emails → `"user"@dept.edu`, an invalid dotted language tag). `onto`'s load sanitizer repairs these (bare **and** embedded mid-text), but building edits *on* an export is still the wrong path — see the reification row. Edit a git-controlled file and `apply-edits` it instead. |
| **WebProtégé silently drops RDF reification (provenance)** | OWLAPI doesn't model RDF reification, so on a round-trip it keeps a `rdf:Statement` node's annotations but discards `rdf:subject/predicate/object` — orphaning the provenance. **Silent**: no error, healthy counts, clean parse. `onto info`/`validate` warn when a file uses reification; `onto diff` flags the actual loss. The OWL-2-native `owl:Axiom` annotation survives where `rdf:Statement` does not. |
| **Verify any round-trip with `onto diff`** | The boundary is lossy by design and the losses are invisible to counts/parsing. `onto diff <canonical> <export>` structurally compares the two and **exits 1 if anything in the canonical is missing from the export** — the only reliable check that a push/export didn't drop data. |
| **`apply-edits` did nothing (`~0 changes`)** | The uploaded ontology's **Ontology IRI must match the project's**, or WebProtégé silently applies 0 changes. `onto` never changes the IRI, so editing the exported/canonical file keeps it aligned. `apply-edits` now warns when 0 changes apply. |
| **`apply-edits` change count looks small** | WebProtégé diffs by **OWL axiom**, not by RDF triple — adding `AllDisjointClasses` + 2 characteristics shows as 3 changes, not ~30 triples. Axioms (incl. bnode-based `AllDisjointClasses`) and property characteristics round-trip correctly. |
| **`validate --reason` and odd datatypes** | HermiT only supports the OWL 2 datatype map; a literal typed `xsd:gYear` etc. would abort it. `onto` auto-relaxes the offending datatype to an opaque string *for the reasoning pass only* (your file is untouched) and reports what it relaxed. Needs Java on PATH. |
| **`wp` selectors** | pinned to WebProtégé `4.0.0-beta-3`. Pin the image and they stay valid; a different image version needs re-grounding the selectors against the live DOM. |
| **Debug a `wp` flow visually** | `wp --headed --debug-dir ./debug create demo -f ontology.owl` |

## Notes
- Tests: `npm test` (live e2e, needs a running instance) and `"$WP_CLI/.venv/bin/python" "$WP_CLI/test/onto_test.py"` (offline, no instance).
- Reverse-engineering notes (GWT-RPC / CHAP / merge-upload) and the strengthening findings live
  in the repo: `references/control-surface.md`, `docs/strengthening.md`, `docs/issues.md`.
- This skill packages an **ontology-editing tool**. Deciding *which* axioms a particular ontology
  should have is domain modeling — a separate, project-specific activity from running these commands.
