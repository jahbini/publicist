#!/usr/bin/env coffee

normalizeText = (value) ->
  String(value ? '').trim()

normalizeKey = (value) ->
  normalizeText(value).toLowerCase()

resolveArtifactPayload = (M, experiment, artifactKey, validator) ->
  value = M.theLowdown(artifactKey)?.value
  return { value, key: artifactKey } if validator(value)

  targetKey = experiment?.artifacts?[artifactKey]?.target
  targetValue = M.theLowdown(targetKey)?.value
  return { value: targetValue, key: targetKey } if targetKey? and validator(targetValue)

  { value, key: artifactKey, targetKey, targetValue }

entryKeyByOrgAudience = (entry) ->
  "#{normalizeKey(entry?.audience)}::#{normalizeKey(entry?.organization)}"

@step =
  desc: 'Merge approved qualified targets into the base publicist contact ledger.'

  action: (L, stepName, M) ->
    experiment = M.theLowdown('experiment.yaml')?.value
    throw new Error "[#{stepName}] Missing experiment.yaml in Memo" unless experiment?

    contactLedgerKey = 'contact_ledger'
    qualifiedTargetsKey = 'qualified_targets'

    contactLedger = await L.need contactLedgerKey
    qualifiedTargets = await L.need qualifiedTargetsKey

    contactLedger = resolveArtifactPayload(M, experiment, contactLedgerKey, (value) -> Array.isArray(value?.entries)).value ? contactLedger
    qualifiedTargets = resolveArtifactPayload(M, experiment, qualifiedTargetsKey, (value) -> Array.isArray(value?.qualified_targets)).value ? qualifiedTargets

    throw new Error "[#{stepName}] Missing required artifact '#{contactLedgerKey}'" unless Array.isArray(contactLedger?.entries)
    throw new Error "[#{stepName}] Missing required artifact '#{qualifiedTargetsKey}'" unless Array.isArray(qualifiedTargets?.qualified_targets)

    existingTargetsArtifact = resolveArtifactPayload M, experiment, 'contact_ledger_with_targets', (value) -> Array.isArray(value?.entries)
    existingLedger = if Array.isArray(existingTargetsArtifact.value?.entries) then existingTargetsArtifact.value.entries else []
    if existingLedger.length is 0
      legacyLedgerTarget = experiment?.artifacts?.contact_ledger_enriched?.target
      legacyLedger = if typeof legacyLedgerTarget is 'string' then M.theLowdown(legacyLedgerTarget)?.value else null
      if Array.isArray(legacyLedger?.entries)
        existingLedger = legacyLedger.entries

    existingByCandidateId = {}
    existingByOrgAudience = {}
    for entry in existingLedger when entry?
      existingByCandidateId[normalizeKey(entry.source_candidate_id)] = entry if normalizeText(entry.source_candidate_id).length
      existingByOrgAudience[entryKeyByOrgAudience(entry)] = entry if normalizeText(entry.organization).length and normalizeText(entry.audience).length

    qualifiedEntries = []
    for target in qualifiedTargets.qualified_targets when normalizeText(target?.organization_name).length
      draftEntry =
        audience: target.audience ? ''
        organization: target.organization_name
        contact_name: 'Review Pending'
        contact_role: target.target_type ? 'unknown'
        contact_channel: target.website ? 'reviewed_email_draft'
        status: 'target_qualified'
        rationale: target.relevance_reason ? 'Approved qualified target.'
        next_action: 'draft_reviewed_outreach'
        review_required: true
        source_candidate_id: target.candidate_id ? null

      preserved = null
      candidateIdKey = normalizeKey(target.candidate_id)
      if candidateIdKey.length and existingByCandidateId[candidateIdKey]?
        preserved = existingByCandidateId[candidateIdKey]
      else
        orgAudienceKey = entryKeyByOrgAudience(draftEntry)
        preserved = existingByOrgAudience[orgAudienceKey] if existingByOrgAudience[orgAudienceKey]?

      if preserved?
        merged = Object.assign {}, draftEntry, preserved
        merged.audience = draftEntry.audience
        merged.organization = draftEntry.organization
        merged.contact_name = preserved.contact_name ? draftEntry.contact_name
        merged.contact_role = preserved.contact_role ? draftEntry.contact_role
        merged.contact_channel = preserved.contact_channel ? draftEntry.contact_channel
        merged.status = 'target_qualified'
        merged.rationale = preserved.rationale ? draftEntry.rationale
        merged.next_action = preserved.next_action ? draftEntry.next_action
        merged.review_required = if preserved.review_required? then preserved.review_required else true
        merged.source_candidate_id = target.candidate_id ? preserved.source_candidate_id ? null
        qualifiedEntries.push merged
      else
        qualifiedEntries.push draftEntry

    mergedEntries = qualifiedEntries.concat(contactLedger.entries ? [])

    payload = Object.assign {}, contactLedger,
      ledger_count: mergedEntries.length
      entries: mergedEntries
      notes: Object.assign {}, contactLedger.notes ? {},
        placeholder_contacts_only: qualifiedEntries.length is 0
        qualified_target_entries: qualifiedEntries.length
        draft_only: true
        no_live_actions: true

    L.make 'contact_ledger_with_targets', payload
    L.done()
    return
