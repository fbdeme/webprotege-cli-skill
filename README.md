# webprotege-cli (skill)

A [Claude Code](https://claude.com/claude-code) skill that lets an agent **drive a self-hosted
[WebProtégé](https://github.com/protegeproject/webprotege) from the command line and edit OWL
ontologies safely**. It wraps the [`webprotege-cli`](https://github.com/fbdeme/webprotege-cli)
project:

- **`wp`** (Node + Playwright) — `signup` / `login` / `projects` / `create` / `export` /
  `apply-edits` against a live instance. The 2019 image has no REST API, so it controls the real
  app via a headless browser.
- **`onto`** (Python, rdflib + owlready2) — structured, validated ontology edits that **refuse to
  reference undeclared entities** (anti-hallucination), preserve the ontology IRI, and can run a
  reasoner (`validate --reason`).

> **Companion:** [`webprotege-selfhost`](https://github.com/fbdeme/webprotege-selfhost) stands up
> the instance this skill talks to. Use it first if you don't have a reachable WebProtégé.

## The idea
Letting an LLM rewrite raw Turtle is hallucination-prone (invented IRIs, dropped triples, broken
syntax). Instead the agent picks a **typed delta command + arguments**; `onto` generates the
triples, checks existence, re-parses, and (optionally) reasons. Then `wp apply-edits` **pushes**
the validated file into the live project as a new revision. Keep a canonical file in git as the
source of truth and push *to* WebProtégé — don't build edits on a fresh export (its serializer
mangles `@`-bearing literals like emails).

## What's in here
| file | purpose |
|---|---|
| `SKILL.md` | the instructions Claude Code reads (setup, command matrix, hybrid loop, gotchas) |
| `scripts/setup.sh` | one-shot bootstrap: clone + `npm install` + `playwright install chromium` + venv + pip |

## Install
Copy this folder into `~/.claude/skills/webprotege-cli/`, or pull it from GitHub:
```bash
mkdir -p ~/.claude/skills/webprotege-cli
curl -sL https://github.com/fbdeme/webprotege-cli-skill/archive/main.tar.gz \
  | tar xz -C ~/.claude/skills/webprotege-cli --strip-components=1
```
Claude then invokes it on requests like *"drive WebProtégé from the CLI"*, *"create a WebProtégé
project"*, *"edit my ontology safely"*, or *"add disjointness axioms"*.

## Quick start
```bash
bash scripts/setup.sh ~/webprotege-cli
export WP_CLI=~/webprotege-cli WP_URL=http://localhost:5000 WP_USER=alice WP_PASS='…'
node "$WP_CLI/src/cli.js" projects
"$WP_CLI/.venv/bin/python" "$WP_CLI/onto.py" info my-ontology.ttl
```

## Pitfalls baked into the guidance
| Pitfall | Rule |
|---|---|
| Export corrupts emails (`"user"@dept.edu`) | Edit a **canonical git file**, not a fresh `wp export`; push with `apply-edits`. (`onto`'s sanitizer repairs bare + embedded emails on load, but the canonical route avoids it.) |
| **Export silently drops RDF reification** | OWLAPI doesn't model `rdf:Statement` reification, so a round-trip strips `rdf:subject/predicate/object` and orphans provenance — no error, healthy counts. `onto info`/`validate` warn; `onto diff` flags the loss. |
| Can't tell if a round-trip lost data | Run `onto diff <canonical> <export>` — structural diff, **exits 1 if anything is missing**. The boundary is lossy by design; never trust it on counts alone. |
| `apply-edits` applies 0 changes silently | The uploaded file's **ontology IRI must match** the project's. `onto` preserves it. |
| `validate --reason` aborts on `xsd:gYear` etc. | `onto` auto-relaxes unsupported datatypes for the reasoning pass (needs Java). |
| `wp` selectors break | Pinned to WebProtégé `4.0.0-beta-3`; pin the image. |

## License
MIT — see [LICENSE](LICENSE).
