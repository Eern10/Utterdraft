# SkillType macOS feature comparison

Checked the installed Wispr Flow Mac workspace and the current SkillType implementation.

| Area | SkillType status / remaining work |
| --- | --- |
| Home | Local overview, dictation counts, recent dictations and routes to Studio, History and workspace tools. |
| Notetaker | Local notes, search, text import and handoff for manual on-device summarization. Meeting recording, folders, share permissions and verified calendar integration still require implementation. |
| Insights | Local dictation totals, speaking speed and streaks. Voice profile and team comparisons are not implemented. |
| Dictionary / Snippets | Personal entries and TSV import. Shared libraries and cross-device sync are not implemented. |
| Style | Per-app presets with Original, Light cleanup and local Polish. Polish is conservative punctuation spacing, not Wispr Flow's rewrite model. |
| Transforms | Local previews, Polish, custom prefix/suffix rules, and an on-device Prompt Engineer preview. System-wide transform shortcuts and automatic transforms need safe focus tests before rollout. |
| Scratchpad | Local notes. A system-wide scratchpad shortcut and floating launcher are not implemented. |
| General / System | Existing Preferences cover permissions, shortcut and backend status. More granular organization is pending. |
| Notetaker / Vibe coding / Connectors / MCP / Team | Settings areas observed in Wispr Flow. SkillType still needs scoped connector authentication, sharing roles, invitation delivery and tests. No third-party account changes were made. |

References: [Auto Cleanup](https://docs.wisprflow.ai/articles/4283510616-Auto-Cleanup%3A-control-how-much-Flow-edits-your-dictation), [Transforms](https://docs.wisprflow.ai/articles/8068950331-how-to-use-transforms-beta), [Command Mode](https://docs.wisprflow.ai/articles/4816967992-how-to-use-command-mode), [MCP setup](https://docs.wisprflow.ai/articles/9551372685-connect-an-mcp-client-to-wispr-flow-remote-mcp-server).
