# =====================================================================
#  ui/project.coffee — publicist UI plugin for the fused pipe_ui_runner
# =====================================================================
#
#  Restores the old publicist ui_server's server-side surface so the
#  project-local ui/index.html (the "Pipeline Monitor" page with the
#  Contact Folders + Advanced/Raw sections) works under the fused node.
#
#  Provides:
#    - 9 POST routes (the human-in-the-loop edit/approve handlers)
#    - augmentStatus(): the 16 publicist_* keys /api/status must carry
#
#  All file IO resolves against ctx.CWD (THE pipe working directory —
#  the fused node chdir's into pipes/<name>/ on switch_pipe). The 9
#  routes already built into the library (status/file/control/kill/
#  launch/human_override/merge_pipe/clear_pipeline_state/switch_pipe)
#  are NOT reimplemented here.
#
#  Ported faithfully from the old ~/publicist/ui_server.coffee.
# =====================================================================
fs   = require 'fs'
path = require 'path'
yaml = require 'js-yaml'

PUBLICIST_SOURCE_RELATIVE_PATH = path.join('source', 'publicist_source.txt')
PUBLICIST_CAMPAIGN_CONFIG_RELATIVE_PATH = path.join('source', 'publicist_campaign.yaml')
DEFAULT_PUBLICIST_SOURCE_TEXT = "Describe this campaign here.\n"
DEFAULT_PUBLICIST_CAMPAIGN_CONFIG_TEXT = """priority_audiences:
  - technical_press
  - industry_partners
  - research_labs
  - pilot_customers
"""

# ---------------------------------------------------------------- helpers
readText = (p, fallback = '') ->
  return fallback unless fs.existsSync(p)
  try fs.readFileSync(p, 'utf8') catch then fallback

writeText = (p, text) ->
  fs.mkdirSync path.dirname(p), { recursive: true }
  fs.writeFileSync p, text, 'utf8'

readYaml = (p) ->
  return {} unless p? and fs.existsSync(p)
  try (yaml.load(fs.readFileSync(p, 'utf8')) ? {}) catch then {}

dumpYaml = (value) ->
  yaml.dump value, { lineWidth: 120, noRefs: true }

normalizeText = (value) -> String(value ? '').trim()
normalizeKey  = (value) -> normalizeText(value).toLowerCase()

isUsableWorkspace = (candidate) ->
  return false unless typeof candidate is 'string' and candidate.length
  try fs.existsSync(candidate) and fs.statSync(candidate).isDirectory() catch then false

baseOf = (workspacePath) ->
  if isUsableWorkspace(workspacePath) then path.resolve(workspacePath) else path.resolve(process.cwd())

ensurePublicistSourceFile = (workspacePath) ->
  base = baseOf(workspacePath)
  sourcePath = path.join(base, PUBLICIST_SOURCE_RELATIVE_PATH)
  writeText(sourcePath, DEFAULT_PUBLICIST_SOURCE_TEXT) unless fs.existsSync(sourcePath)
  sourcePath

ensurePublicistCampaignConfigFile = (workspacePath) ->
  base = baseOf(workspacePath)
  configPath = path.join(base, PUBLICIST_CAMPAIGN_CONFIG_RELATIVE_PATH)
  writeText(configPath, DEFAULT_PUBLICIST_CAMPAIGN_CONFIG_TEXT) unless fs.existsSync(configPath)
  configPath

publicistArtifactPaths = (workspacePath) ->
  relative = (name) -> path.join('out', name)
  {
    source_material: relative('source_material.yaml')
    audience_suggestions: relative('audience_suggestions.yaml')
    audience_profiles: relative('audience_profiles.yaml')
    contact_ledger: relative('contact_ledger.yaml')
    message_drafts: relative('message_drafts.yaml')
    review_decisions: relative('review_decisions.yaml')
    outreach_log: relative('outreach_log.yaml')
    sqlite_load_report: relative('sqlite_load_report.yaml')
    sqlite_init_report: relative('sqlite_init_report.yaml')
    sqlite_write_report: relative('sqlite_write_report.yaml')
    sqlite_insights: relative('sqlite_insights.yaml')
    next_actions: relative('next_actions.yaml')
    research_requests: relative('research_requests.yaml')
    research_results: relative('research_results.yaml')
    target_candidates: relative('target_candidates.yaml')
    qualified_targets: relative('qualified_targets.yaml')
    contact_discovery_requests: relative('contact_discovery_requests.yaml')
    contact_page_results: relative('contact_page_results.yaml')
    enriched_drafts: relative('enriched_drafts.yaml')
    review_packet: relative('review_packet.md')
  }

resolveReviewDecisionsPaths = (workspacePath) ->
  base = baseOf(workspacePath)
  {
    workspace: base
    decisionsPath: path.join(base, 'out', 'review_decisions.yaml')
    draftsPath: path.join(base, 'out', 'message_drafts.yaml')
    enrichedDraftsPath: path.join(base, 'out', 'enriched_drafts.yaml')
    packetPath: path.join(base, 'out', 'review_packet.md')
  }

# ---------------------------------------------------------------- readers
readPublicistReviewUi = (workspacePath) ->
  { workspace: base, decisionsPath, draftsPath, enrichedDraftsPath, packetPath } = resolveReviewDecisionsPaths(workspacePath)
  artifactPaths = publicistArtifactPaths(base)
  decisionsDoc = if fs.existsSync(decisionsPath) then readYaml(decisionsPath) else {}
  decisions = if Array.isArray(decisionsDoc?.decisions) then decisionsDoc.decisions else []
  draftsDoc = if fs.existsSync(draftsPath) then readYaml(draftsPath) else {}
  drafts = if Array.isArray(draftsDoc?.drafts) then draftsDoc.drafts else []
  draftsById = {}
  for draft in drafts when draft?.draft_id?
    draftsById[draft.draft_id] = draft
  matchedDraftCount = 0
  groups = { pending_review: [], approved: [], rejected: [], revise: [] }
  for entry in decisions
    joinedEntry = Object.assign {}, entry
    if draftsById[joinedEntry.draft_id]?
      joinedEntry.draft = draftsById[joinedEntry.draft_id]
      matchedDraftCount += 1
    decision = String(entry?.decision ? 'pending_review').trim().toLowerCase()
    if decision in ['approved', 'approve'] or entry?.approved_for_send is true
      groups.approved.push joinedEntry
    else if decision in ['rejected', 'reject']
      groups.rejected.push joinedEntry
    else if decision is 'revise'
      groups.revise.push joinedEntry
    else
      groups.pending_review.push joinedEntry
  reviewPacketPath = if fs.existsSync(packetPath) then path.relative(base, packetPath) else 'out/review_packet.md'
  {
    path: if fs.existsSync(decisionsPath) then path.relative(base, decisionsPath) else 'out/review_decisions.yaml'
    workspace: base
    drafts_path: if fs.existsSync(draftsPath) then path.relative(base, draftsPath) else 'out/message_drafts.yaml'
    enriched_drafts_path: if fs.existsSync(enrichedDraftsPath) then path.relative(base, enrichedDraftsPath) else 'out/enriched_drafts.yaml'
    review_packet_path: reviewPacketPath
    source_material_path: artifactPaths.source_material
    audience_profiles_path: artifactPaths.audience_profiles
    contact_ledger_path: artifactPaths.contact_ledger
    matched_draft_count: matchedDraftCount
    draft_count: drafts.length
    counts:
      pending_review: groups.pending_review.length
      approved: groups.approved.length
      rejected: groups.rejected.length
      revise: groups.revise.length
    groups: groups
  }

readPublicistEnrichedDraftsUi = (workspacePath) ->
  base = baseOf(workspacePath)
  enrichedPath = path.join(base, 'out', 'enriched_drafts.yaml')
  doc = if fs.existsSync(enrichedPath) then readYaml(enrichedPath) else {}
  rows = if Array.isArray(doc?.enriched_drafts) then doc.enriched_drafts else []
  rowsByDraftId = {}
  for row in rows when row?.draft_id?
    rowsByDraftId[row.draft_id] = row
  {
    path: if fs.existsSync(enrichedPath) then path.relative(base, enrichedPath) else 'out/enriched_drafts.yaml'
    workspace: base
    summary: doc?.summary ? {}
    draft_count: doc?.draft_count ? rows.length
    enriched_count: doc?.enriched_count ? 0
    enriched_drafts: rows
    by_draft_id: rowsByDraftId
  }

readPublicistSqliteInsightsUi = (workspacePath) ->
  base = baseOf(workspacePath)
  insightsPath = path.join(base, 'out', 'sqlite_insights.yaml')
  insightsDoc = if fs.existsSync(insightsPath) then readYaml(insightsPath) else {}
  artifactPaths = publicistArtifactPaths(base)
  {
    path: if fs.existsSync(insightsPath) then path.relative(base, insightsPath) else 'out/sqlite_insights.yaml'
    workspace: base
    sqlite_load_report_path: artifactPaths.sqlite_load_report
    sqlite_init_report_path: artifactPaths.sqlite_init_report
    sqlite_write_report_path: artifactPaths.sqlite_write_report
    summary: insightsDoc?.summary ? { db_available: false }
    counts_by_audience: if Array.isArray(insightsDoc?.counts_by_audience) then insightsDoc.counts_by_audience else []
    pending_outreach: if Array.isArray(insightsDoc?.pending_outreach) then insightsDoc.pending_outreach else []
    empty_audiences: if Array.isArray(insightsDoc?.empty_audiences) then insightsDoc.empty_audiences else []
    recent_activity: if Array.isArray(insightsDoc?.recent_activity) then insightsDoc.recent_activity else []
  }

readPublicistResearchRequestsUi = (workspacePath) ->
  base = baseOf(workspacePath)
  requestsPath = path.join(base, 'out', 'research_requests.yaml')
  requestsDoc = if fs.existsSync(requestsPath) then readYaml(requestsPath) else {}
  artifactPaths = publicistArtifactPaths(base)
  requests = if Array.isArray(requestsDoc?.research_requests) then requestsDoc.research_requests else []
  groups = { approved_for_research: [], rejected: [], planned_only: [] }
  for entry in requests
    status = String(entry?.status ? 'planned_only').trim().toLowerCase()
    if status is 'approved_for_research'
      groups.approved_for_research.push entry
    else if status is 'rejected'
      groups.rejected.push entry
    else
      groups.planned_only.push entry
  {
    path: if fs.existsSync(requestsPath) then path.relative(base, requestsPath) else 'out/research_requests.yaml'
    workspace: base
    next_actions_path: artifactPaths.next_actions
    summary: requestsDoc?.summary ? {}
    counts:
      approved_for_research: groups.approved_for_research.length
      rejected: groups.rejected.length
      planned_only: groups.planned_only.length
    groups: groups
  }

readPublicistResearchResultsUi = (workspacePath) ->
  base = baseOf(workspacePath)
  resultsPath = path.join(base, 'out', 'research_results.yaml')
  resultsDoc = if fs.existsSync(resultsPath) then readYaml(resultsPath) else {}
  requestsPath = path.join(base, 'out', 'research_requests.yaml')
  requestsDoc = if fs.existsSync(requestsPath) then readYaml(requestsPath) else {}
  artifactPaths = publicistArtifactPaths(base)
  requests = if Array.isArray(requestsDoc?.research_requests) then requestsDoc.research_requests else []
  requestsById = {}
  for row in requests when row?.request_id?
    requestsById[row.request_id] = row
  enrichedResults = []
  for row in (resultsDoc?.results ? [])
    request = requestsById[row?.request_id] ? {}
    enrichedResults.push Object.assign {}, row,
      request_status: request.status ? null
      request_allowed_domains: if Array.isArray(request.allowed_domains) then request.allowed_domains else []
      request_reviewed_at: request.reviewed_at ? null
  enrichedSkipped = []
  for row in (resultsDoc?.skipped ? [])
    request = requestsById[row?.request_id] ? {}
    enrichedSkipped.push Object.assign {}, row,
      request_status: request.status ? null
      request_allowed_domains: if Array.isArray(request.allowed_domains) then request.allowed_domains else []
      request_reviewed_at: request.reviewed_at ? null
  {
    path: if fs.existsSync(resultsPath) then path.relative(base, resultsPath) else 'out/research_results.yaml'
    workspace: base
    research_requests_path: artifactPaths.research_requests
    target_candidates_path: artifactPaths.target_candidates
    enriched_drafts_path: artifactPaths.enriched_drafts
    review_packet_path: artifactPaths.review_packet
    summary: resultsDoc?.summary ? {}
    results: enrichedResults
    skipped: enrichedSkipped
  }

readPublicistTargetCandidatesUi = (workspacePath) ->
  base = baseOf(workspacePath)
  candidatesPath = path.join(base, 'out', 'target_candidates.yaml')
  candidatesDoc = if fs.existsSync(candidatesPath) then readYaml(candidatesPath) else {}
  candidates = if Array.isArray(candidatesDoc?.target_candidates) then candidatesDoc.target_candidates else []
  artifactPaths = publicistArtifactPaths(base)
  groups = {}
  for row in candidates when row?.audience?
    groups[row.audience] ?= []
    groups[row.audience].push row
  {
    path: if fs.existsSync(candidatesPath) then path.relative(base, candidatesPath) else 'out/target_candidates.yaml'
    workspace: base
    research_results_path: artifactPaths.research_results
    qualified_targets_path: artifactPaths.qualified_targets
    contact_discovery_requests_path: artifactPaths.contact_discovery_requests
    review_packet_path: artifactPaths.review_packet
    summary: candidatesDoc?.summary ? {}
    target_candidates: candidates
    groups: groups
  }

readPublicistQualifiedTargetsUi = (workspacePath) ->
  base = baseOf(workspacePath)
  qualifiedPath = path.join(base, 'out', 'qualified_targets.yaml')
  doc = if fs.existsSync(qualifiedPath) then readYaml(qualifiedPath) else {}
  rows = if Array.isArray(doc?.qualified_targets) then doc.qualified_targets else []
  groups = {}
  for row in rows when row?.audience?
    groups[row.audience] ?= []
    groups[row.audience].push row
  {
    path: if fs.existsSync(qualifiedPath) then path.relative(base, qualifiedPath) else 'out/qualified_targets.yaml'
    workspace: base
    summary: doc?.summary ? {}
    qualified_targets: rows
    groups: groups
  }

readPublicistContactLedgerUi = (workspacePath) ->
  base = baseOf(workspacePath)
  ledgerPath = path.join(base, 'out', 'contact_ledger.yaml')
  doc = if fs.existsSync(ledgerPath) then readYaml(ledgerPath) else {}
  entries = if Array.isArray(doc?.entries) then doc.entries else []
  groups = {}
  for row in entries when row?.audience?
    groups[row.audience] ?= []
    groups[row.audience].push row
  {
    path: if fs.existsSync(ledgerPath) then path.relative(base, ledgerPath) else 'out/contact_ledger.yaml'
    workspace: base
    summary:
      ledger_count: doc?.ledger_count ? entries.length
      placeholder_contacts_only: doc?.notes?.placeholder_contacts_only ? null
      qualified_target_entries: doc?.notes?.qualified_target_entries ? 0
      contact_page_results_merged: doc?.notes?.contact_page_results_merged ? 0
    entries: entries
    groups: groups
  }

readPublicistNextActionsUi = (workspacePath) ->
  base = baseOf(workspacePath)
  actionsPath = path.join(base, 'out', 'next_actions.yaml')
  doc = if fs.existsSync(actionsPath) then readYaml(actionsPath) else {}
  {
    path: if fs.existsSync(actionsPath) then path.relative(base, actionsPath) else 'out/next_actions.yaml'
    workspace: base
    summary: doc?.summary ? {}
    follow_up_contacts: if Array.isArray(doc?.follow_up_contacts) then doc.follow_up_contacts else []
    audiences_to_expand: if Array.isArray(doc?.audiences_to_expand) then doc.audiences_to_expand else []
    drafts_needing_review: if Array.isArray(doc?.drafts_needing_review) then doc.drafts_needing_review else []
    stale_items: if Array.isArray(doc?.stale_items) then doc.stale_items else []
  }

readPublicistContactDiscoveryUi = (workspacePath) ->
  base = baseOf(workspacePath)
  requestsPath = path.join(base, 'out', 'contact_discovery_requests.yaml')
  doc = if fs.existsSync(requestsPath) then readYaml(requestsPath) else {}
  requests = if Array.isArray(doc?.contact_discovery_requests) then doc.contact_discovery_requests else []
  artifactPaths = publicistArtifactPaths(base)
  counts = { approved: 0, rejected: 0, planned_only: 0 }
  for request in requests
    for row in (request.proposed_urls ? [])
      status = String(row?.review_status ? 'planned_only').trim().toLowerCase()
      if status is 'approved'
        counts.approved += 1
      else if status is 'rejected'
        counts.rejected += 1
      else
        counts.planned_only += 1
  {
    path: if fs.existsSync(requestsPath) then path.relative(base, requestsPath) else 'out/contact_discovery_requests.yaml'
    workspace: base
    qualified_targets_path: artifactPaths.qualified_targets
    contact_page_results_path: artifactPaths.contact_page_results
    summary: doc?.summary ? {}
    counts: counts
    contact_discovery_requests: requests
  }

readPublicistContactPageResultsUi = (workspacePath) ->
  base = baseOf(workspacePath)
  resultsPath = path.join(base, 'out', 'contact_page_results.yaml')
  doc = if fs.existsSync(resultsPath) then readYaml(resultsPath) else {}
  artifactPaths = publicistArtifactPaths(base)
  {
    path: if fs.existsSync(resultsPath) then path.relative(base, resultsPath) else 'out/contact_page_results.yaml'
    workspace: base
    contact_discovery_requests_path: artifactPaths.contact_discovery_requests
    review_packet_path: artifactPaths.review_packet
    summary: doc?.summary ? {}
    results: if Array.isArray(doc?.results) then doc.results else []
    skipped: if Array.isArray(doc?.skipped) then doc.skipped else []
  }

readPublicistOutreachLogUi = (workspacePath) ->
  base = baseOf(workspacePath)
  logPath = path.join(base, 'out', 'outreach_log.yaml')
  doc = if fs.existsSync(logPath) then readYaml(logPath) else {}
  entries = if Array.isArray(doc?.entries) then doc.entries else []
  artifactPaths = publicistArtifactPaths(base)
  groups = { not_sent: [], sent_manually: [], replied: [], follow_up_needed: [], closed: [] }
  for entry in entries
    status = String(entry?.status ? 'not_sent').trim().toLowerCase()
    if groups[status]?
      groups[status].push entry
    else
      groups.not_sent.push entry
  {
    path: if fs.existsSync(logPath) then path.relative(base, logPath) else 'out/outreach_log.yaml'
    workspace: base
    message_drafts_path: artifactPaths.message_drafts
    review_decisions_path: artifactPaths.review_decisions
    summary: doc?.summary ? {}
    groups: groups
    entries: entries
  }

readPublicistSourceUi = (workspacePath) ->
  base = baseOf(workspacePath)
  sourcePath = ensurePublicistSourceFile(base)
  {
    path: path.relative(base, sourcePath)
    workspace: base
    text: readText(sourcePath, DEFAULT_PUBLICIST_SOURCE_TEXT)
  }

readPublicistCampaignConfigUi = (workspacePath) ->
  base = baseOf(workspacePath)
  configPath = ensurePublicistCampaignConfigFile(base)
  {
    path: path.relative(base, configPath)
    workspace: base
    text: readText(configPath, DEFAULT_PUBLICIST_CAMPAIGN_CONFIG_TEXT)
  }

readPublicistAudienceSuggestionsUi = (workspacePath) ->
  base = baseOf(workspacePath)
  suggestionsPath = path.join(base, 'out', 'audience_suggestions.yaml')
  doc = if fs.existsSync(suggestionsPath) then readYaml(suggestionsPath) else {}
  {
    path: if fs.existsSync(suggestionsPath) then path.relative(base, suggestionsPath) else 'out/audience_suggestions.yaml'
    workspace: base
    summary: doc?.summary ? {}
    audience_suggestions: if Array.isArray(doc?.audience_suggestions) then doc.audience_suggestions else []
    configured_audience_hints: if Array.isArray(doc?.configured_audience_hints) then doc.configured_audience_hints else []
    configured_priority_audiences: if Array.isArray(doc?.configured_priority_audiences) then doc.configured_priority_audiences else []
  }

bestFolderKey = (row = {}) ->
  candidateId = normalizeText(row?.source_candidate_id ? row?.candidate_id)
  return "candidate:#{candidateId}" if candidateId.length
  organization = normalizeText(row?.organization ? row?.organization_name)
  audience = normalizeText(row?.audience ? row?.audience_label)
  return "org:#{normalizeKey(audience)}::#{normalizeKey(organization)}" if organization.length or audience.length
  draftId = normalizeText(row?.draft_id)
  return "draft:#{draftId}" if draftId.length
  requestId = normalizeText(row?.request_id ? row?.source_request_id)
  return "request:#{requestId}" if requestId.length
  "folder:unknown:#{Math.random().toString(36).slice(2, 10)}"

readPublicistContactFoldersUi = (workspacePath) ->
  base = baseOf(workspacePath)
  artifactPaths = publicistArtifactPaths(base)
  readDoc = (relativePath) ->
    full = path.join(base, relativePath)
    if fs.existsSync(full) then readYaml(full) else {}
  ledgerDoc = readDoc(artifactPaths.contact_ledger)
  targetCandidatesDoc = readDoc(artifactPaths.target_candidates)
  qualifiedTargetsDoc = readDoc(artifactPaths.qualified_targets)
  researchRequestsDoc = readDoc(artifactPaths.research_requests)
  researchResultsDoc = readDoc(artifactPaths.research_results)
  contactDiscoveryDoc = readDoc(artifactPaths.contact_discovery_requests)
  contactPageResultsDoc = readDoc(artifactPaths.contact_page_results)
  messageDraftsDoc = readDoc(artifactPaths.message_drafts)
  reviewDecisionsDoc = readDoc(artifactPaths.review_decisions)
  outreachLogDoc = readDoc(artifactPaths.outreach_log)
  enrichedDraftsDoc = readDoc(artifactPaths.enriched_drafts)

  folders = {}
  foldersList = []
  requestLinks = {}
  draftsById = {}
  reviewDecisionsByDraftId = {}
  outreachByDraftId = {}
  enrichedByDraftId = {}

  ensureFolder = (seed = {}) ->
    key = bestFolderKey(seed)
    unless folders[key]?
      folder =
        key: key
        identity:
          organization: normalizeText(seed?.organization ? seed?.organization_name) or null
          audience: normalizeText(seed?.audience ? seed?.audience_label) or null
          website: normalizeText(seed?.website) or null
          target_type: normalizeText(seed?.target_type) or null
          status: normalizeText(seed?.status) or null
          source_candidate_id: normalizeText(seed?.source_candidate_id ? seed?.candidate_id) or null
          draft_id: normalizeText(seed?.draft_id) or null
        research:
          requests: []
          results: []
          cleaned_excerpts: []
        target_review:
          candidate: null
          qualified_target: null
        contact_discovery:
          request_id: null
          proposed_urls: []
          approved_urls: []
          page_results: []
          emails: []
          forms: []
          rejected_forms: []
          socials: []
          preferred_contact_method: null
        draft:
          draft_id: normalizeText(seed?.draft_id) or null
          subject: null
          email_body: null
          draft: null
          enriched: null
          review_decision: null
        outreach:
          status: null
          sent_manually_at: null
          response_status: null
          follow_up_date: null
          notes: null
          entry: null
        header:
          organization: normalizeText(seed?.organization ? seed?.organization_name) or 'not yet available'
          audience: normalizeText(seed?.audience ? seed?.audience_label) or 'not yet available'
          target_status: normalizeText(seed?.status ? seed?.review_status) or 'not yet available'
          preferred_contact_method: 'not yet available'
          draft_review_status: 'not yet available'
          outreach_status: 'not yet available'
        artifacts: artifactPaths
        request_ids: []
      folders[key] = folder
      foldersList.push folder
    folder = folders[key]
    folder.identity.organization ?= normalizeText(seed?.organization ? seed?.organization_name) or null
    folder.identity.audience ?= normalizeText(seed?.audience ? seed?.audience_label) or null
    folder.identity.website ?= normalizeText(seed?.website) or null
    folder.identity.target_type ?= normalizeText(seed?.target_type) or null
    folder.identity.status ?= normalizeText(seed?.status) or null
    folder.identity.source_candidate_id ?= normalizeText(seed?.source_candidate_id ? seed?.candidate_id) or null
    folder.identity.draft_id ?= normalizeText(seed?.draft_id) or null
    folder.header.organization = folder.identity.organization ? folder.header.organization
    folder.header.audience = folder.identity.audience ? folder.header.audience
    folder

  addRequestLink = (folder, requestId) ->
    requestId = normalizeText requestId
    return unless requestId.length
    folder.request_ids.push requestId unless folder.request_ids.includes(requestId)
    requestLinks[requestId] ?= []
    requestLinks[requestId].push folder unless requestLinks[requestId].includes(folder)

  dedupeBy = (rows, keyFn) ->
    seen = new Set()
    out = []
    for row in rows when row?
      key = keyFn row
      continue if seen.has key
      seen.add key
      out.push row
    out

  attachDraftBundleToFolder = (folder, draftRow, reviewRow, enrichedRow, outreachRow) ->
    return unless folder?
    if draftRow?
      folder.identity.draft_id = normalizeText(draftRow.draft_id) or folder.identity.draft_id
      folder.draft.draft_id = normalizeText(draftRow.draft_id) or folder.draft.draft_id
      folder.draft.subject = draftRow.subject ? folder.draft.subject
      folder.draft.email_body = draftRow.email_body ? folder.draft.email_body
      folder.draft.draft = draftRow
    if reviewRow?
      folder.draft.review_decision = reviewRow
      folder.header.draft_review_status = normalizeText(reviewRow.decision) or folder.header.draft_review_status
    if enrichedRow?
      folder.draft.enriched = enrichedRow
      addRequestLink folder, requestId for requestId in (enrichedRow.matched_request_ids ? [])
    if outreachRow?
      folder.outreach.status = normalizeText(outreachRow.status) or folder.outreach.status
      folder.outreach.sent_manually_at = outreachRow.sent_manually_at ? folder.outreach.sent_manually_at
      folder.outreach.response_status = outreachRow.response_status ? folder.outreach.response_status
      folder.outreach.follow_up_date = outreachRow.follow_up_date ? folder.outreach.follow_up_date
      folder.outreach.notes = outreachRow.notes ? folder.outreach.notes
      folder.outreach.entry = outreachRow
      folder.header.outreach_status = folder.outreach.status ? folder.header.outreach_status

  preferredFoldersForDraft = (draftId) ->
    draftId = normalizeText draftId
    draftRow = draftsById[draftId] ? null
    enrichedRow = enrichedByDraftId[draftId] ? null
    linked = []
    for requestId in (enrichedRow?.matched_request_ids ? [])
      linked = linked.concat(requestLinks[normalizeText(requestId)] ? [])
    linked = dedupeBy linked, (folder) -> folder?.key ? ''
    if linked.length is 0 and draftRow?
      audienceKey = normalizeKey(draftRow.audience_label ? draftRow.audience)
      linked = foldersList.filter (folder) ->
        return false unless folder?
        return false unless folder.target_review.qualified_target? or folder.target_review.candidate? or folder.identity.source_candidate_id?
        normalizeKey(folder.identity.audience) is audienceKey
    qualified = linked.filter (folder) -> folder?.target_review?.qualified_target?
    return qualified if qualified.length
    approved = linked.filter (folder) ->
      normalizeText(folder?.target_review?.candidate?.review_status).toLowerCase() is 'approved'
    return approved if approved.length
    return linked if linked.length
    baseRow = draftRow ? reviewDecisionsByDraftId[draftId] ? outreachByDraftId[draftId] ? enrichedByDraftId[draftId] ? { draft_id: draftId }
    [ensureFolder(baseRow)]

  for row in (ledgerDoc?.entries ? []) when row?
    folder = ensureFolder row
    folder.identity.status = normalizeText(row.status) or folder.identity.status
    folder.contact_discovery.preferred_contact_method = row.preferred_contact_method ? folder.contact_discovery.preferred_contact_method
    folder.header.target_status = folder.identity.status ? 'not yet available'
    if row.preferred_contact_method?
      method = row.preferred_contact_method
      folder.header.preferred_contact_method = if normalizeText(method.value).length then "#{method.type}: #{method.value}" else (method.type ? 'not yet available')

  for row in (targetCandidatesDoc?.target_candidates ? []) when row?
    folder = ensureFolder row
    folder.identity.website ?= normalizeText(row.website) or null
    folder.identity.target_type ?= normalizeText(row.target_type) or null
    folder.target_review.candidate = row
    folder.header.target_status = normalizeText(row.review_status) or folder.header.target_status
    addRequestLink folder, row.source_request_id

  for row in (qualifiedTargetsDoc?.qualified_targets ? []) when row?
    folder = ensureFolder row
    folder.identity.website = normalizeText(row.website) or folder.identity.website
    folder.identity.target_type = normalizeText(row.target_type) or folder.identity.target_type
    folder.identity.status = 'target_qualified'
    folder.target_review.qualified_target = row
    folder.header.target_status = 'target_qualified'
    addRequestLink folder, row.source_request_id

  for row in (messageDraftsDoc?.drafts ? []) when row?.draft_id?
    draftsById[normalizeText(row.draft_id)] = row

  for row in (reviewDecisionsDoc?.decisions ? []) when row?.draft_id?
    reviewDecisionsByDraftId[normalizeText(row.draft_id)] = row

  for row in (enrichedDraftsDoc?.enriched_drafts ? []) when row?.draft_id?
    enrichedByDraftId[normalizeText(row.draft_id)] = row

  for row in (outreachLogDoc?.entries ? []) when row?.draft_id?
    outreachByDraftId[normalizeText(row.draft_id)] = row

  for request in (researchRequestsDoc?.research_requests ? []) when request?
    linkedFolders = requestLinks[normalizeText(request.request_id)] ? []
    if linkedFolders.length is 0
      linkedFolders = [ensureFolder(request)]
      addRequestLink linkedFolders[0], request.request_id
    for folder in linkedFolders
      folder.research.requests.push request unless folder.research.requests.includes(request)

  for result in (researchResultsDoc?.results ? []) when result?
    linkedFolders = requestLinks[normalizeText(result.request_id)] ? []
    if linkedFolders.length is 0
      linkedFolders = [ensureFolder(result)]
      addRequestLink linkedFolders[0], result.request_id
    for folder in linkedFolders
      folder.research.results.push result unless folder.research.results.includes(result)
      excerpt = normalizeText(result.short_text_excerpt)
      folder.research.cleaned_excerpts.push excerpt if excerpt.length and not folder.research.cleaned_excerpts.includes(excerpt)

  for request in (contactDiscoveryDoc?.contact_discovery_requests ? []) when request?
    folder = ensureFolder request
    folder.contact_discovery.request_id = request.request_id ? folder.contact_discovery.request_id
    folder.contact_discovery.proposed_urls = request.proposed_urls ? []
    folder.contact_discovery.approved_urls = (request.proposed_urls ? []).filter (row) -> normalizeText(row?.review_status).toLowerCase() is 'approved'

  for result in (contactPageResultsDoc?.results ? []) when result?
    folder = ensureFolder result
    folder.contact_discovery.page_results.push result
    folder.contact_discovery.emails = dedupeBy(folder.contact_discovery.emails.concat(result.found_emails ? []), (value) -> normalizeKey(value))
    folder.contact_discovery.forms = dedupeBy(folder.contact_discovery.forms.concat(result.found_contact_forms ? []), (row) -> "#{normalizeText(row?.method)} #{normalizeText(row?.url)}")
    folder.contact_discovery.rejected_forms = dedupeBy(folder.contact_discovery.rejected_forms.concat(result.rejected_forms ? []), (row) -> "#{normalizeText(row?.method)} #{normalizeText(row?.url)} #{normalizeText(row?.reason)}")
    folder.contact_discovery.socials = dedupeBy(folder.contact_discovery.socials.concat(result.found_social_links ? []), (value) -> normalizeKey(value))

  draftIds = dedupeBy([
    Object.keys(draftsById)...
    Object.keys(reviewDecisionsByDraftId)...
    Object.keys(enrichedByDraftId)...
    Object.keys(outreachByDraftId)...
  ], (value) -> normalizeText(value))

  for draftId in draftIds when normalizeText(draftId).length
    draftRow = draftsById[draftId] ? null
    reviewRow = reviewDecisionsByDraftId[draftId] ? null
    enrichedRow = enrichedByDraftId[draftId] ? null
    outreachRow = outreachByDraftId[draftId] ? null
    for folder in preferredFoldersForDraft(draftId)
      attachDraftBundleToFolder folder, draftRow, reviewRow, enrichedRow, outreachRow

  foldersList = foldersList.map (folder) ->
    folder.research.requests = dedupeBy folder.research.requests, (row) -> normalizeText(row?.request_id)
    folder.research.results = dedupeBy folder.research.results, (row) -> "#{normalizeText(row?.request_id)} #{normalizeText(row?.url)}"
    folder.contact_discovery.page_results = dedupeBy folder.contact_discovery.page_results, (row) -> normalizeText(row?.url)
    folder.identity.organization ?= 'not yet available'
    folder.identity.audience ?= 'not yet available'
    folder.identity.website ?= folder.draft.draft?.target_website ? null
    folder.identity.status ?= normalizeText(folder.target_review.candidate?.review_status) or 'not yet available'
    folder.header.organization = folder.identity.organization ? 'not yet available'
    folder.header.audience = folder.identity.audience ? 'not yet available'
    folder.header.target_status = folder.identity.status ? 'not yet available'
    unless normalizeText(folder.header.preferred_contact_method).length and folder.header.preferred_contact_method isnt 'not yet available'
      pref = folder.contact_discovery.preferred_contact_method
      if pref?
        folder.header.preferred_contact_method = if normalizeText(pref.value).length then "#{pref.type}: #{pref.value}" else (pref.type ? 'not yet available')
    folder.header.draft_review_status = normalizeText(folder.draft.review_decision?.decision) or folder.header.draft_review_status
    folder.header.outreach_status = folder.outreach.status ? folder.header.outreach_status
    folder

  foldersList.sort (a, b) ->
    String(a.header.organization ? '').localeCompare(String(b.header.organization ? '')) or String(a.header.audience ? '').localeCompare(String(b.header.audience ? ''))

  {
    workspace: base
    summary:
      folder_count: foldersList.length
    folders: foldersList
    artifact_paths: artifactPaths
  }

# ---------------------------------------------------------------- savers
saveTargetCandidateUpdate = (workspacePath, payload) ->
  base = baseOf(workspacePath)
  candidatesPath = path.join(base, 'out', 'target_candidates.yaml')
  return { ok: false, error: 'target candidates file not found', path: candidatesPath } unless fs.existsSync(candidatesPath)
  doc = readYaml(candidatesPath)
  candidates = if Array.isArray(doc?.target_candidates) then doc.target_candidates.slice() else []
  candidateId = String(payload?.candidate_id ? '').trim()
  return { ok: false, error: 'candidate_id is required', path: candidatesPath } unless candidateId.length
  statusText = String(payload?.review_status ? '').trim().toLowerCase()
  normalizedStatus = switch statusText
    when 'approved', 'approve' then 'approved'
    when 'rejected', 'reject' then 'rejected'
    when 'maybe_later', 'maybe', 'later', 'pending', 'pending_review' then 'maybe_later'
    else null
  return { ok: false, error: "invalid review_status '#{statusText}'", path: candidatesPath } unless normalizedStatus?
  entryIndex = candidates.findIndex (entry) -> String(entry?.candidate_id ? '').trim() is candidateId
  return { ok: false, error: "candidate_id not found '#{candidateId}'", path: candidatesPath } unless entryIndex >= 0
  currentEntry = candidates[entryIndex] ? {}
  nextEntry = Object.assign {}, currentEntry,
    review_status: normalizedStatus
    reviewer_notes: String(payload?.reviewer_notes ? '')
    reviewed_at: new Date().toISOString()
  candidates[entryIndex] = nextEntry
  groups = {}
  byAudience = {}
  byTargetType = {}
  byConfidence = {}
  for row in candidates when row?.audience?
    groups[row.audience] ?= []
    groups[row.audience].push row
    byAudience[row.audience] = (byAudience[row.audience] ? 0) + 1
    byTargetType[row.target_type] = (byTargetType[row.target_type] ? 0) + 1 if row?.target_type?
    byConfidence[row.confidence] = (byConfidence[row.confidence] ? 0) + 1 if row?.confidence?
  nextDoc = if doc? and typeof doc is 'object' and not Array.isArray(doc) then Object.assign({}, doc) else {}
  nextDoc.target_candidates = candidates
  nextDoc.groups_by_audience = groups
  nextDoc.summary = Object.assign {}, nextDoc.summary ? {},
    total_candidates: candidates.length
    by_audience: byAudience
    by_target_type: byTargetType
    by_confidence: byConfidence
    suggestion_only: true
  writeText candidatesPath, dumpYaml(nextDoc)
  { ok: true, workspace: base, path: candidatesPath, candidate: nextEntry }

saveContactDiscoveryUpdate = (workspacePath, payload) ->
  base = baseOf(workspacePath)
  requestsPath = path.join(base, 'out', 'contact_discovery_requests.yaml')
  return { ok: false, error: 'contact discovery requests file not found', path: requestsPath } unless fs.existsSync(requestsPath)
  doc = readYaml(requestsPath)
  requests = if Array.isArray(doc?.contact_discovery_requests) then doc.contact_discovery_requests.slice() else []
  requestId = String(payload?.request_id ? '').trim()
  urlText = String(payload?.url ? '').trim()
  return { ok: false, error: 'request_id is required', path: requestsPath } unless requestId.length
  return { ok: false, error: 'url is required', path: requestsPath } unless urlText.length
  statusText = String(payload?.review_status ? '').trim().toLowerCase()
  normalizedStatus = switch statusText
    when 'approved', 'approve' then 'approved'
    when 'rejected', 'reject' then 'rejected'
    when 'planned_only', 'pending' then 'planned_only'
    else null
  return { ok: false, error: "invalid review_status '#{statusText}'", path: requestsPath } unless normalizedStatus?
  requestIndex = requests.findIndex (entry) -> String(entry?.request_id ? '').trim() is requestId
  return { ok: false, error: "request_id not found '#{requestId}'", path: requestsPath } unless requestIndex >= 0
  request = Object.assign {}, requests[requestIndex]
  proposedUrls = if Array.isArray(request.proposed_urls) then request.proposed_urls.slice() else []
  urlIndex = proposedUrls.findIndex (entry) -> String(entry?.url ? '').trim() is urlText
  return { ok: false, error: "url not found '#{urlText}'", path: requestsPath } unless urlIndex >= 0
  currentUrl = proposedUrls[urlIndex] ? {}
  nextUrl = Object.assign {}, currentUrl,
    review_status: normalizedStatus
    reviewer_notes: String(payload?.reviewer_notes ? '')
    reviewed_at: new Date().toISOString()
  proposedUrls[urlIndex] = nextUrl
  request.proposed_urls = proposedUrls
  requests[requestIndex] = request
  counts = { approved: 0, rejected: 0, planned_only: 0 }
  for row in requests
    for proposed in (row.proposed_urls ? [])
      status = String(proposed?.review_status ? 'planned_only').trim().toLowerCase()
      if status is 'approved'
        counts.approved += 1
      else if status is 'rejected'
        counts.rejected += 1
      else
        counts.planned_only += 1
  nextDoc = if doc? and typeof doc is 'object' and not Array.isArray(doc) then Object.assign({}, doc) else {}
  nextDoc.contact_discovery_requests = requests
  nextDoc.summary = Object.assign {}, nextDoc.summary ? {},
    total_requests: requests.length
    total_proposed_urls: requests.reduce(((sum, row) -> sum + (row.proposed_urls ? []).length), 0)
    suggestion_only: true
  writeText requestsPath, dumpYaml(nextDoc)
  { ok: true, workspace: base, path: requestsPath, proposed_url: nextUrl, counts: counts }

saveReviewDecisionUpdate = (workspacePath, payload) ->
  { workspace, decisionsPath } = resolveReviewDecisionsPaths(workspacePath)
  return { ok: false, error: 'review decisions file not found', path: decisionsPath } unless fs.existsSync(decisionsPath)
  doc = readYaml(decisionsPath)
  decisions = if Array.isArray(doc?.decisions) then doc.decisions.slice() else []
  draftId = String(payload?.draft_id ? '').trim()
  return { ok: false, error: 'draft_id is required', path: decisionsPath } unless draftId.length
  decisionText = String(payload?.decision ? '').trim().toLowerCase()
  normalizedDecision = switch decisionText
    when 'approved', 'approve' then 'approved'
    when 'rejected', 'reject' then 'rejected'
    when 'revise' then 'revise'
    when 'pending', 'pending_review' then 'pending_review'
    else null
  return { ok: false, error: "invalid decision '#{decisionText}'", path: decisionsPath } unless normalizedDecision?
  reviewerNotes = String(payload?.reviewer_notes ? '')
  entryIndex = decisions.findIndex (entry) -> String(entry?.draft_id ? '').trim() is draftId
  return { ok: false, error: "draft_id not found '#{draftId}'", path: decisionsPath } unless entryIndex >= 0
  reviewedAt = new Date().toISOString()
  currentEntry = decisions[entryIndex] ? {}
  nextEntry = Object.assign {}, currentEntry,
    decision: normalizedDecision
    reviewer_notes: reviewerNotes
    approved_for_send: normalizedDecision is 'approved'
    reviewed_at: reviewedAt
  decisions[entryIndex] = nextEntry
  nextDoc = if doc? and typeof doc is 'object' and not Array.isArray(doc) then Object.assign({}, doc) else {}
  nextDoc.decisions = decisions
  nextDoc.decision_count = decisions.length
  writeText decisionsPath, dumpYaml(nextDoc)
  { ok: true, workspace: workspace, path: decisionsPath, entry: nextEntry }

saveDraftUpdate = (workspacePath, payload) ->
  { workspace, draftsPath } = resolveReviewDecisionsPaths(workspacePath)
  return { ok: false, error: 'message drafts file not found', path: draftsPath } unless fs.existsSync(draftsPath)
  doc = readYaml(draftsPath)
  drafts = if Array.isArray(doc?.drafts) then doc.drafts.slice() else []
  draftId = String(payload?.draft_id ? '').trim()
  return { ok: false, error: 'draft_id is required', path: draftsPath } unless draftId.length
  entryIndex = drafts.findIndex (entry) -> String(entry?.draft_id ? '').trim() is draftId
  return { ok: false, error: "draft_id not found '#{draftId}'", path: draftsPath } unless entryIndex >= 0
  currentEntry = drafts[entryIndex] ? {}
  nextEntry = Object.assign {}, currentEntry
  nextEntry.subject = payload.subject if typeof payload.subject is 'string'
  nextEntry.email_body = payload.email_body if typeof payload.email_body is 'string'
  nextEntry.revised_by_human = true
  nextEntry.revised_at = new Date().toISOString()
  drafts[entryIndex] = nextEntry
  nextDoc = if doc? and typeof doc is 'object' and not Array.isArray(doc) then Object.assign({}, doc) else {}
  nextDoc.drafts = drafts
  nextDoc.draft_count = drafts.length
  writeText draftsPath, dumpYaml(nextDoc)
  { ok: true, workspace: workspace, path: draftsPath, draft: nextEntry }

saveResearchRequestUpdate = (workspacePath, payload) ->
  base = baseOf(workspacePath)
  requestsPath = path.join(base, 'out', 'research_requests.yaml')
  return { ok: false, error: 'research requests file not found', path: requestsPath } unless fs.existsSync(requestsPath)
  doc = readYaml(requestsPath)
  requests = if Array.isArray(doc?.research_requests) then doc.research_requests.slice() else []
  requestId = String(payload?.request_id ? '').trim()
  return { ok: false, error: 'request_id is required', path: requestsPath } unless requestId.length
  statusText = String(payload?.status ? '').trim().toLowerCase()
  normalizedStatus = switch statusText
    when 'approved_for_research', 'approve', 'approved' then 'approved_for_research'
    when 'rejected', 'reject' then 'rejected'
    when 'planned_only', 'pending' then 'planned_only'
    else null
  return { ok: false, error: "invalid status '#{statusText}'", path: requestsPath } unless normalizedStatus?
  entryIndex = requests.findIndex (entry) -> String(entry?.request_id ? '').trim() is requestId
  return { ok: false, error: "request_id not found '#{requestId}'", path: requestsPath } unless entryIndex >= 0
  currentEntry = requests[entryIndex] ? {}
  nextEntry = Object.assign {}, currentEntry,
    status: normalizedStatus
    review_required: true
    reviewed_at: new Date().toISOString()
  if typeof payload.allowed_domains is 'string'
    nextEntry.allowed_domains = String(payload.allowed_domains).split(',').map((value) -> String(value ? '').trim()).filter((value) -> value.length)
  else if Array.isArray(payload.allowed_domains)
    nextEntry.allowed_domains = payload.allowed_domains.map((value) -> String(value ? '').trim()).filter((value) -> value.length)
  nextEntry.reviewer_notes = payload.reviewer_notes if typeof payload.reviewer_notes is 'string'
  requests[entryIndex] = nextEntry
  nextDoc = if doc? and typeof doc is 'object' and not Array.isArray(doc) then Object.assign({}, doc) else {}
  nextDoc.research_requests = requests
  nextDoc.request_count = requests.length
  writeText requestsPath, dumpYaml(nextDoc)
  { ok: true, workspace: base, path: requestsPath, request: nextEntry }

saveOutreachLogUpdate = (workspacePath, payload) ->
  base = baseOf(workspacePath)
  logPath = path.join(base, 'out', 'outreach_log.yaml')
  return { ok: false, error: 'outreach log file not found', path: logPath } unless fs.existsSync(logPath)
  doc = readYaml(logPath)
  entries = if Array.isArray(doc?.entries) then doc.entries.slice() else []
  draftId = String(payload?.draft_id ? '').trim()
  return { ok: false, error: 'draft_id is required', path: logPath } unless draftId.length
  validStatuses = new Set(['not_sent', 'sent_manually', 'replied', 'follow_up_needed', 'closed'])
  statusText = String(payload?.status ? '').trim().toLowerCase()
  return { ok: false, error: "invalid status '#{statusText}'", path: logPath } unless validStatuses.has(statusText)
  entryIndex = entries.findIndex (entry) -> String(entry?.draft_id ? '').trim() is draftId
  return { ok: false, error: "draft_id not found '#{draftId}'", path: logPath } unless entryIndex >= 0
  currentEntry = entries[entryIndex] ? {}
  nextEntry = Object.assign {}, currentEntry, { status: statusText }
  if typeof payload.sent_manually_at is 'string'
    nextEntry.sent_manually_at = String(payload.sent_manually_at).trim() or null
  else if statusText is 'sent_manually' and not normalizeText(currentEntry.sent_manually_at).length
    nextEntry.sent_manually_at = new Date().toISOString()
  nextEntry.response_status = (String(payload.response_status).trim() or 'none') if typeof payload.response_status is 'string'
  nextEntry.follow_up_date = (String(payload.follow_up_date).trim() or null) if typeof payload.follow_up_date is 'string'
  nextEntry.notes = payload.notes if typeof payload.notes is 'string'
  entries[entryIndex] = nextEntry
  nextDoc = if doc? and typeof doc is 'object' and not Array.isArray(doc) then Object.assign({}, doc) else {}
  nextDoc.entries = entries
  nextDoc.entry_count = entries.length
  nextDoc.summary =
    not_sent: entries.filter((entry) -> String(entry?.status ? 'not_sent') is 'not_sent').length
    sent_manually: entries.filter((entry) -> String(entry?.status ? '') is 'sent_manually').length
    replied: entries.filter((entry) -> String(entry?.status ? '') is 'replied').length
    follow_up_needed: entries.filter((entry) -> String(entry?.status ? '') is 'follow_up_needed').length
    closed: entries.filter((entry) -> String(entry?.status ? '') is 'closed').length
  writeText logPath, dumpYaml(nextDoc)
  { ok: true, workspace: base, path: logPath, entry: nextEntry }

savePublicistSourceUpdate = (workspacePath, payload) ->
  base = baseOf(workspacePath)
  sourcePath = ensurePublicistSourceFile(base)
  text = if typeof payload?.text is 'string' then payload.text else ''
  writeText sourcePath, text
  { ok: true, workspace: base, path: sourcePath, text: readText(sourcePath, '') }

savePublicistCampaignConfigUpdate = (workspacePath, payload) ->
  base = baseOf(workspacePath)
  configPath = path.join(base, PUBLICIST_CAMPAIGN_CONFIG_RELATIVE_PATH)
  text = if typeof payload?.text is 'string' then payload.text else ''
  try
    parsed = yaml.load(text)
    throw new Error 'campaign config must parse to an object or array' unless parsed? and typeof parsed is 'object'
  catch err
    return { ok: false, error: "yaml parse failed: #{String(err?.message ? err)}", workspace: base, path: configPath }
  writeText configPath, text
  { ok: true, workspace: base, path: configPath, text: readText(configPath, '') }

addAudienceSuggestionToCampaignConfig = (workspacePath, payload) ->
  base = baseOf(workspacePath)
  configPath = ensurePublicistCampaignConfigFile(base)
  audienceName = String(payload?.name ? '').trim()
  return { ok: false, error: 'name is required', workspace: base, path: configPath } unless audienceName.length
  doc = readYaml(configPath)
  doc = {} unless doc? and typeof doc is 'object' and not Array.isArray(doc)
  priorities = if Array.isArray(doc.priority_audiences) then doc.priority_audiences.slice() else []
  priorities.push audienceName unless priorities.includes(audienceName)
  doc.priority_audiences = priorities
  writeText configPath, dumpYaml(doc)
  { ok: true, workspace: base, path: configPath, added: audienceName, text: readText(configPath, '') }

# ---------------------------------------------------------------- plugin
module.exports =
  init: (ctx) ->
    makeHandler = (saveFn) ->
      (req, res) ->
        bodyText = await ctx.readRequestBody(req)
        payload = {}
        try
          payload = JSON.parse(bodyText or '{}')
        catch
          return ctx.sendJson res, 400, { ok: false, error: 'invalid json body' }
        result = saveFn(ctx.CWD, payload)
        ctx.sendJson res, (if result?.ok is true then 200 else 400), result

    routes: [
      { method: 'POST', path: '/api/review_decision',            handler: makeHandler(saveReviewDecisionUpdate) }
      { method: 'POST', path: '/api/message_draft',              handler: makeHandler(saveDraftUpdate) }
      { method: 'POST', path: '/api/research_request',           handler: makeHandler(saveResearchRequestUpdate) }
      { method: 'POST', path: '/api/target_candidate',           handler: makeHandler(saveTargetCandidateUpdate) }
      { method: 'POST', path: '/api/contact_discovery_request',  handler: makeHandler(saveContactDiscoveryUpdate) }
      { method: 'POST', path: '/api/outreach_log',               handler: makeHandler(saveOutreachLogUpdate) }
      { method: 'POST', path: '/api/publicist_source',           handler: makeHandler(savePublicistSourceUpdate) }
      { method: 'POST', path: '/api/publicist_campaign_config',  handler: makeHandler(savePublicistCampaignConfigUpdate) }
      { method: 'POST', path: '/api/publicist_campaign_add_audience', handler: makeHandler(addAudienceSuggestionToCampaignConfig) }
    ]

    augmentStatus: (status) ->
      ws = ctx.CWD
      status.publicist_review = readPublicistReviewUi(ws)
      status.publicist_source = readPublicistSourceUi(ws)
      status.publicist_campaign_config = readPublicistCampaignConfigUi(ws)
      status.publicist_audience_suggestions = readPublicistAudienceSuggestionsUi(ws)
      status.publicist_enriched_drafts = readPublicistEnrichedDraftsUi(ws)
      status.publicist_sqlite_insights = readPublicistSqliteInsightsUi(ws)
      status.publicist_research_requests = readPublicistResearchRequestsUi(ws)
      status.publicist_research_results = readPublicistResearchResultsUi(ws)
      status.publicist_target_candidates = readPublicistTargetCandidatesUi(ws)
      status.publicist_qualified_targets = readPublicistQualifiedTargetsUi(ws)
      status.publicist_contact_discovery_requests = readPublicistContactDiscoveryUi(ws)
      status.publicist_contact_page_results = readPublicistContactPageResultsUi(ws)
      status.publicist_contact_ledger = readPublicistContactLedgerUi(ws)
      status.publicist_contact_folders = readPublicistContactFoldersUi(ws)
      status.publicist_outreach_log = readPublicistOutreachLogUi(ws)
      status.publicist_next_actions = readPublicistNextActionsUi(ws)
      return
