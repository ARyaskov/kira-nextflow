// Validate the complete finite set before starting tasks that share a publication path.
workflow UNIQUE_SAMPLES {
    take:
    samples

    main:
    checked = samples
        .map { row ->
            def id = row[0].id
            if (!(id instanceof String) || !(id ==~ /[A-Za-z0-9][A-Za-z0-9_.-]{0,127}/)) {
                error('Expected a safe sample identifier in meta.id')
            }
            tuple(id, row)
        }
        .groupTuple()
        .map { id, rows ->
            if (rows.size() != 1) {
                error("Duplicate sample identifier: ${id}")
            }
            rows[0]
        }

    emit:
    unique_rows = checked
}
