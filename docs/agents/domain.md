# Domain docs

This repo has one Salesforce Metadata Insight context. Its canonical glossary is `GLOSSARY.md` at the repo root; architecture decisions live in `docs/adr/`.

## Before exploring

- Read `GLOSSARY.md` for domain terms.
- Read the ADRs in `docs/adr/` that touch the area being changed.
- Proceed without calling out a missing glossary or ADR. Add a term only when it is resolved; do not create a second glossary in `CONTEXT.md`.

## Use the glossary

Use the canonical term in code discussions, issues, and tests. If a needed concept is absent, first check whether the project already uses another term. Update `GLOSSARY.md` when the domain language is resolved.

## Respect ADRs

Surface any conflict with an accepted ADR instead of silently overriding it. Record a new ADR only for a hard-to-reverse decision with meaningful alternatives and a reason future maintainers would not otherwise know.
