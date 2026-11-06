# UI review artifacts

These images render the actual LWC source in a local Microsoft Edge harness.
Lightning controls and server responses are simulated. They do not show a
deployed UI or live Salesforce data, and do not close Lightning/LWS or assistive
technology validation.

- [Guided Home, paused/unavailable example](home-desktop.png)
- [Search, available example](search-desktop.png)
- [Search at a 390px mobile viewport](search-mobile.png)
- [Basic Navigator, available example](navigator-desktop.png)

`local-browser-check.json` records the local browser checks. `validation.json`
records native check-only tests, Jest, source hashes and unresolved gates.
See [implementation and API details](../../ui-redesign.md).
