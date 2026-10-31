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

const call = (over: object) => ({
  component: 'ToolUse', requestId: 'toolu_2',
  props: { tool_use_id: 'toolu_2', tool: 'Bash', input: { command: 'git log -3' }, isRunning: false, isErrored: false, isInterrupted: false, output: { stdout: '', stderr: '' }, ...over },
} as const)

for (const surface of ['terminal', 'desktop'] as const) {
  test(`the tool name is green when done, red when failed, on ${surface}`, async $ => {
    let ui = await $.ui.mount({ plugin: 'tool-blocks', surface, ...call({}) })
    expect((await ui.find({ type: 'Text', text: /^Bash$/ }))?.props).toMatchObject({ color: 'success', bold: true })
    await ui.unmount()
    ui = await $.ui.mount({ plugin: 'tool-blocks', surface, ...call({ isErrored: true }) })
    expect((await ui.find({ type: 'Text', text: /^Bash$/ }))?.props).toMatchObject({ color: 'error' })
    await ui.unmount()
  })

  test(`a reply is drawn as markdown with no circle on ${surface}`, async $ => {
    const ui = await $.ui.mount({ plugin: 'tool-blocks', surface, component: 'AssistantMessage', requestId: 'm1',
      props: { text: 'Hola **mundo**', isFirstOfReply: true } })
    expect(await ui.find({ type: 'Markdown' })).toBeDefined()
    await ui.unmount()
  })
}

for (const surface of ['terminal', 'desktop'] as const) {
  test(`a running call pads its own bottom, a finished one leaves it to the result, on ${surface}`, async $ => {
    let ui = await $.ui.mount({ plugin: 'tool-blocks', surface, ...call({ isRunning: true, output: undefined }) })
    expect((await ui.find({ type: 'Box' }))?.props).toMatchObject({ paddingBottom: 1 })
    await ui.unmount()
    // Input still streaming: not running yet, no output either.
    ui = await $.ui.mount({ plugin: 'tool-blocks', surface, ...call({ input: {}, output: undefined }) })
    expect((await ui.find({ type: 'Box' }))?.props).toMatchObject({ paddingBottom: 1 })
    expect((await ui.find({ type: 'Text', text: /^Bash$/ }))?.props.color).toBeUndefined()
    await ui.unmount()
    ui = await $.ui.mount({ plugin: 'tool-blocks', surface, ...call({}) })
    expect((await ui.find({ type: 'Box' }))?.props).toMatchObject({ paddingBottom: 0 })
    await ui.unmount()
  })
}
