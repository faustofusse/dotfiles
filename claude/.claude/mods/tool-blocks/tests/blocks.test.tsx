import { test, expect } from 'claude-code/testing'

const ROW = {
  component: 'ToolUse',
  requestId: 'toolu_1',
  props: { tool_use_id: 'toolu_1', tool: 'Bash', input: { command: 'ls' }, isRunning: false, isErrored: false, isInterrupted: false },
} as const

for (const surface of ['terminal', 'desktop'] as const) {
  test(`the engine's own row is kept, on a background, on ${surface}`, async ($, on) => {
    // Stands in for Claude Code's row.
    on('ui.render', { component: 'ToolUse' }, ($, e) => {
      const { Text } = $.ui.resolve(e)
      return <Text bold>Bash(ls)</Text>
    })
    const ui = await $.ui.mount({ plugin: 'tool-blocks', surface, ...ROW })
    expect(await ui.find({ type: 'Text', text: 'Bash(ls)' })).toBeDefined()
    await ui.unmount()
  })
}

for (const surface of ['terminal', 'desktop'] as const) {
  test(`a folded run is drawn full width on ${surface}`, async $ => {
    const call = { tool: 'Read', input: { file_path: '/a' }, isRunning: false, isErrored: false, isInterrupted: false }
    const ui = await $.ui.mount({
      plugin: 'tool-blocks', surface, component: 'ToolGroup', requestId: 'g1',
      props: { calls: [call, call, { ...call, tool: 'Bash' }], isActive: false, isExpanded: false },
    })
    expect(await ui.find({ type: 'Text', text: /Read 2 files, ran 1 command \(ctrl\+o to expand\)/ })).toBeDefined()
    await ui.unmount()
  })
}
