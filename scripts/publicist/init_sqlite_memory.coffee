#!/usr/bin/env coffee

fs = require 'fs'
path = require 'path'
{ DatabaseSync } = require 'node:sqlite'

@step =
  desc: 'Initialize the dedicated publicist SQLite memory database.'

  action: (L, stepName, M) ->
    experiment = M.theLowdown('experiment.yaml')?.value
    throw new Error "[#{stepName}] Missing experiment.yaml in Memo" unless experiment?

    # The db is PER-WORKSPACE runtime (resolve against CWD, like
    # write_sqlite_memory / query_sqlite_memory). The schema is SHARED project
    # content at <project>/db/publicist/schema.sql — NOT in a pipe workspace.
    #
    # Octopus layout (pipeline-pipes): this step script lives at
    # <project>/scripts/publicist/init_sqlite_memory.coffee, so the project
    # root is two levels up from __dirname. We resolve the schema there rather
    # than against env/EXEC — under the shared @jahbini/pipeline runner EXEC is
    # the package dir (node_modules/@jahbini/pipeline), which does NOT hold the
    # project's db/. See GPT/publicist_draft_agent/modernization_shared_pipeline.md.
    projectRoot = path.resolve __dirname, '..', '..'
    rawSchema = String(M.getStepParam(stepName, 'schema_path') ? 'db/publicist/schema.sql')
    sqlitePath = path.resolve String(M.getStepParam(stepName, 'sqlite_db') ? experiment.run?['runtime.sqlite'] ? 'runtime/publicist.sqlite')
    schemaPath = if path.isAbsolute(rawSchema) then rawSchema else path.resolve(projectRoot, rawSchema)

    throw new Error "[#{stepName}] Missing schema file '#{schemaPath}'" unless fs.existsSync(schemaPath)

    fs.mkdirSync path.dirname(sqlitePath), { recursive: true }
    schemaText = fs.readFileSync(schemaPath, 'utf8')
    dbExisted = fs.existsSync(sqlitePath)
    db = new DatabaseSync sqlitePath

    try
      db.exec schemaText
    finally
      db.close()

    report =
      generated_for: experiment.run?.campaign_name
      sqlite_path: sqlitePath
      schema_path: schemaPath
      db_existed_before: dbExisted
      db_available: true
      initialized_at: new Date().toISOString()

    L.make 'sqlite_init_report', report
    L.done()
    return
