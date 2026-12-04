# Useful skills for working on SI Notify

Skills are instruction packs for AI coding assistants (here, Claude Code). They help whoever builds or maintains the app; people who only use the app need none of them. Only collections whose licence file was read and is open source are listed (checked 2026-12-04).

| Skill | Collection (licence) | Useful here for |
|---|---|---|
| `test-driven-development` | superpowers (MIT) | Writing the failing test before a fix or feature |
| `systematic-debugging` | superpowers (MIT) | Flaky screen tests and server bugs: find the cause first |
| `verification-before-completion` | superpowers (MIT) | Not calling something done without test output |
| `brainstorming` | superpowers (MIT) | Settling a design such as [two-way messages](two-way-plan.md) |
| `code-review` | mattpocock-skills (MIT) | Reviewing a change before it is pushed |
| `09-web-security` | Claude-Code-CyberSecurity-Skill (MIT) | Reviewing the server's requests and pairing |
| `17-mobile-security` | Claude-Code-CyberSecurity-Skill (MIT) | Reviewing the iPhone app's storage and transport |
| `20-supply-chain-security` | Claude-Code-CyberSecurity-Skill (MIT) | Dependency updates and the GitHub pipeline |
| `13-crypto-analysis` | Claude-Code-CyberSecurity-Skill (MIT) | The address finder's encryption and TLS settings |
| `a11y-debugging` | chrome-devtools-mcp (Apache-2.0) | Accessibility of the server's web page |
| `skill-creator` | skill-creator (Apache-2.0) | Writing a project skill, for example "release SI Notify" |

## For users of the app

The user-facing information is the [English guide](../README.md) and the [Chinese guide](../README.zh-CN.md). To hook an AI tool up to the app, follow "Connect AI assistants and agents" in the server's README; no skill is needed.
