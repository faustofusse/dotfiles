import type { Register, ToolGroupCall } from 'claude-code'

// What a folded run says per tool, as Claude Code words it: the verb while
// the run is live, the verb once done, and the noun (singular, plural).
const WORDS: Record<string, [string, string, string, string]> = {
  Read: ['Reading', 'Read', 'file', 'files'],
  Grep: ['Searching for', 'Searched for', 'pattern', 'patterns'],
  Glob: ['Searching for', 'Searched for', 'pattern', 'patterns'],
  LS: ['Listing', 'Listed', 'directory', 'directories'],
  Bash: ['Running', 'Ran', 'command', 'commands'],
}

// `Read 2 files, ran 1 command` as pieces, the counts marked to draw bold as
// Claude Code draws them.
type Piece = { text: string; bold: boolean }
const groupParts = (calls: ReadonlyArray<ToolGroupCall>, isActive: boolean): Piece[] => {
  const counts = new Map<string, number>()
  for (const c of calls) counts.set(c.tool, (counts.get(c.tool) ?? 0) + 1)
  return [...counts].map(([tool, n], i) => {
    const w = WORDS[tool]
    const verb = w ? w[isActive ? 0 : 1] : tool
    const noun = w ? w[n === 1 ? 2 : 3] : n === 1 ? 'call' : 'calls'
    const lead = i === 0 ? verb : `, ${verb.toLowerCase()}`
    return [
      { text: `${lead} `, bold: false },
      { text: String(n), bold: true },
      { text: ` ${noun}`, bold: false },
    ]
  }).flat()
}

// Keeps Claude Code's own tool rows (output, diffs, error colours) and puts a
// shaded box behind them, so tool calls read apart from replies. Raw hex, a
// step lighter than a dark terminal background: change it to taste.
const BG = '#262c38'

// The theme's own colour for the person's prompt row, so the padding added
// around it matches the bar Claude Code already draws.
const USER_BG = 'userMessageBackground'

export const register: Register = on => {
  // A row opens with a blank line so a reply ends visibly before it. No bottom
  // padding here: the output is a ToolResult drawn right under the row.
  on('ui.render', { component: 'ToolUse' }, async ($, e, next) => {
    const { Box } = $.ui.resolve(e)
    return <Box marginTop={1} backgroundColor={BG}>{await next(e)}</Box>
  })

  // The output closes the call's block, so the padding line goes under it.
  on('ui.render', { component: 'ToolResult' }, async ($, e, next) => {
    const { Box } = $.ui.resolve(e)
    return <Box paddingBottom={1} backgroundColor={BG}>{await next(e)}</Box>
  })

  // A folded run (`Read 1 file`) is Claude Code's own line only as wide as its
  // text, and it refuses any width around its rows, so the folded line is drawn
  // here, full width. Unfolded (ctrl+o, --verbose), Claude Code draws the rows.
  on('ui.render', { component: 'ToolGroup' }, async ($, e, next) => {
    if (e.props.isExpanded) return next(e)
    const { Box, Text } = $.ui.resolve(e)
    return (
      <Box marginTop={1} paddingY={1} paddingLeft={2} width="100%" backgroundColor={BG}>
        <Text wrap="truncate-end">
          {groupParts(e.props.calls, e.props.isActive).map(p =>
            p.bold ? <Text bold>{p.text}</Text> : p.text)}
          {e.props.isActive ? '…' : ' (ctrl+o to expand)'}
        </Text>
      </Box>
    )
  })

  // The person's own prompts get a blank line above, outside the bar, and a
  // line of padding below; the row's own opening blank line is in the bar.
  on('ui.render', { component: 'UserMessage' }, async ($, e, next) => {
    if (e.props.origin.kind !== 'composer') return next(e)
    const { Box } = $.ui.resolve(e)
    return <Box marginTop={1} paddingBottom={1} backgroundColor={USER_BG}>{await next(e)}</Box>
  })
}
