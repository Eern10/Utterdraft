# Claude Desktop demo

This local MCP service provides one tool, `transcribe`. An empty request uses SkillType’s bundled demo audio. The tool does not read the microphone, note library, dictation history, or clipboard. It returns the transcript to the calling client.

Install the locked dependencies with `npm ci --ignore-scripts`; keep the files under `~/Library/Application Support/SkillType/MCP/`. Add a single `skilltype` entry to Claude Desktop’s MCP configuration using an absolute Node executable and the absolute path to `server.mjs` as its only argument. Preserve other settings. Restart Claude Desktop after changing its configuration or the server script.

In SkillType → Preferences → MCP, the Claude card first checks the local configuration. Ask Claude to call the tool with no arguments, then refresh status in SkillType. The local service records only a private timestamped success marker for a completed bundled-demo call from a client identifying as Claude. It does not store transcripts or credentials. The marker means the demo succeeded, not that the client is currently online.

With the main SkillType app and its bundled model installed, run `node claude.test.mjs` in this directory. It uses the bundled demo and a synthetic client identity with an isolated home folder; it does not authenticate to Claude, send a message, or change your actual settings.
