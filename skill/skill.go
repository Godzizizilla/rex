// Package skill embeds the agent skill (SKILL.md) that teaches coding agents
// how to use vouch. `vouch skill install` writes it to ~/.claude/skills/vouch.
package skill

import _ "embed"

//go:embed SKILL.md
var Content string
