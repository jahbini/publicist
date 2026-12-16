fs = require 'fs'
path = require 'path'

# Mirrors the shape of seed_story_sqlite.coffee in this same directory.
# Instead of reading markdown stories from `stories_md`, this step reads
# OpenAI ChatGPT export JSON files (conversations-NNN.json) from a
# configured directory, linearises each conversation's message tree,
# splits messages into turn-window segments, and saves each segment as a
# `storyByID{<id>}.json` record so the existing KAG flow
# (oracle_ask_sqlite, prepare_kag_segments_sqlite) treats each segment
# as one KAG unit.

clean = (txt) ->
  s = String(txt ? '')
  s = s.replace(/&(rsquo|lsquo|apos|#39);/gi, "'")
  s = s.replace(/&(rdquo|ldquo|quot);/gi, '"')
  s = s.replace(/&[a-zA-Z#0-9]+;/g, ' ')
  s = s.replace(/[ \t]+/g, ' ')
  s.trim()

safe = (txt) ->
  String(txt ? '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '') or 'untitled'

# Extract plain text from a ChatGPT message node, handling text /
# multimodal / code / execution_output / tether content types.
extractContent = (msg) ->
  return '' unless msg?.content?
  c = msg.content
  if c.content_type is 'text' and Array.isArray(c.parts)
    return c.parts.filter((p) -> typeof p is 'string' and p.length).join('\n').trim()
  if c.content_type is 'multimodal_text' and Array.isArray(c.parts)
    pieces = []
    for p in c.parts
      if typeof p is 'string' and p.length
        pieces.push p
      else if p?.text and typeof p.text is 'string'
        pieces.push p.text
      else if p?.content_type is 'image_asset_pointer'
        pieces.push '[image]'
    return pieces.join('\n').trim()
  if c.content_type is 'code' and typeof c.text is 'string'
    return c.text.trim()
  if c.content_type is 'execution_output' and typeof c.text is 'string'
    return '[output] ' + c.text.trim()
  if Array.isArray(c.parts)
    return c.parts.filter((p) -> typeof p is 'string').join('\n').trim()
  if typeof c.text is 'string'
    return c.text.trim()
  ''

# Walk up parent pointers from current_node to root, then reverse to get
# the active conversation thread (post any regenerations).
linearise = (mapping, currentNode) ->
  return [] unless mapping? and typeof mapping is 'object'
  startId = currentNode
  if not startId? or not mapping[startId]?
    leaves = (id for id, node of mapping when not node?.children?.length)
    return [] unless leaves.length
    startId = leaves[0]
  chain = []
  seen = new Set()
  cursor = startId
  while cursor? and mapping[cursor]? and not seen.has(cursor)
    seen.add cursor
    chain.push mapping[cursor]
    cursor = mapping[cursor].parent
  chain.reverse()
  chain

# Group a flat message list into overlapping turn-windows.
buildSegments = (messages, windowSize, stride) ->
  segments = []
  return segments if messages.length is 0
  if messages.length <= windowSize
    segments.push messages.slice()
    return segments
  start = 0
  loop
    stop = Math.min(start + windowSize, messages.length)
    segments.push messages[start...stop]
    break if stop >= messages.length
    start += stride
  segments

renderSegmentText = (segmentMessages) ->
  parts = []
  for m in segmentMessages
    content = clean(m.content)
    continue unless content.length
    parts.push "[#{m.role}]\n#{content}"
  parts.join("\n\n").trim()

@step =
  desc: "Seed storyByID sqlite records from ChatGPT export turn-window segments"

  action: (S) ->
    existingStories = S.theLowdown('allStories.jsonl')?.value
    existingStories = [] unless Array.isArray existingStories

    if existingStories.length > 0
      storyIDs = []
      for story in existingStories
        storyID = story?.story_id
        continue unless storyID?
        storyIDs.push storyID
      console.log "[seed_chat_sqlite] sqlite already seeded, segments:", storyIDs.length
      S.make 'story_seed_ids', storyIDs
      S.done()
      return

    chatExportDir = String(S.param('chat_export_dir', '') ? '').trim()
    throw new Error "[#{S.stepName}] chat_export_dir is required (recipe or override)" unless chatExportDir.length
    throw new Error "[#{S.stepName}] chat_export_dir not found: #{chatExportDir}" unless fs.existsSync(chatExportDir)

    windowSize = Number(S.param('segment_messages', 6)) or 6
    stride = Number(S.param('segment_stride', 4)) or 4
    throw new Error "[#{S.stepName}] segment_messages must be >= 2" unless windowSize >= 2
    throw new Error "[#{S.stepName}] segment_stride must be >= 1 and <= segment_messages" unless stride >= 1 and stride <= windowSize

    includeRolesParam = S.param('include_roles', ['user', 'assistant']) ? ['user', 'assistant']
    includeRoles = new Set(String(r).toLowerCase() for r in includeRolesParam)

    convFiles = fs.readdirSync(chatExportDir)
      .filter (n) -> /^conversations-\d+\.json$/.test(n)
      .sort()
    throw new Error "[#{S.stepName}] no conversations-NNN.json files found in #{chatExportDir}" if convFiles.length is 0

    console.log "[seed_chat_sqlite] export dir: #{chatExportDir}"
    console.log "[seed_chat_sqlite] conversation files: #{convFiles.length} (#{convFiles.join(', ')})"

    storyIDs = []
    totalConvos = 0
    skippedEmpty = 0
    totalMessages = 0
    totalSegments = 0

    for convFile in convFiles
      fullPath = path.join chatExportDir, convFile
      raw = fs.readFileSync fullPath, 'utf8'
      parsed = JSON.parse raw
      unless Array.isArray(parsed)
        console.log "[seed_chat_sqlite] WARN: #{convFile} is not an array; skipping"
        continue

      for convo in parsed
        totalConvos += 1
        continue unless convo? and typeof convo is 'object'
        chain = linearise(convo.mapping ? {}, convo.current_node ? null)

        messages = []
        for node in chain
          msg = node?.message
          continue unless msg?
          role = String(msg?.author?.role ? '').toLowerCase()
          continue unless includeRoles.has(role)
          text = extractContent(msg)
          continue unless text.length > 0
          messages.push
            role: role
            content: text
            create_time: msg.create_time ? null

        if messages.length is 0
          skippedEmpty += 1
          continue

        totalMessages += messages.length
        convoId = String(convo.id ? convo.conversation_id ? "convo-#{totalConvos}")
        convoTitle = String(convo.title ? '').trim() or convoId
        convoIdSafe = safe(convoId)

        segments = buildSegments(messages, windowSize, stride)
        for segMessages, segIdx in segments
          text = renderSegmentText segMessages
          continue unless text.length > 0
          segOrdinal = String(segIdx + 1).padStart(3, '0')
          segmentStoryId = "#{convoIdSafe}__seg_#{segOrdinal}"
          segmentTitle = "#{convoTitle} (seg #{segOrdinal} of #{segments.length})"
          story =
            story_id: segmentStoryId
            title: segmentTitle
            text: text
            source:
              kind: 'chatgpt_segment'
              conversation_id: convoId
              conversation_title: convoTitle
              segment_ordinal: segIdx + 1
              segment_count: segments.length
              message_count: segMessages.length
              window_size: windowSize
              stride: stride
              source_file: convFile
          S.saveThis "storyByID{#{segmentStoryId}}.json", story
          storyIDs.push segmentStoryId
          totalSegments += 1

    console.log "[seed_chat_sqlite] conversations scanned: #{totalConvos}"
    console.log "[seed_chat_sqlite] conversations with content: #{totalConvos - skippedEmpty}"
    console.log "[seed_chat_sqlite] total messages (user+assistant): #{totalMessages}"
    console.log "[seed_chat_sqlite] segments seeded as stories: #{totalSegments} (window=#{windowSize}, stride=#{stride})"

    S.make 'story_seed_ids', storyIDs
    S.done()
    return
