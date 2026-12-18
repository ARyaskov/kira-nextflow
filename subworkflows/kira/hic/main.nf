include { UNIQUE_SAMPLES } from '../common'
include { KIRA_BAM as COLLATE } from '../../../modules/kira/bam'
include { KIRA_PAIRS as CONTACTS } from '../../../modules/kira/pairs'

workflow KIRA_HIC {
    take:
    alignments
    chrom_sizes
    resolutions

    main:
    UNIQUE_SAMPLES(alignments)
    COLLATE(UNIQUE_SAMPLES.out.unique_rows.map { meta, path -> tuple(meta, 'collate', [path], [:]) })
    CONTACTS(
        COLLATE.out.primary.map { meta, bam ->
            tuple(meta, 'process', [bam, chrom_sizes], [drop_sam: true, json: true, resolution: resolutions])
        }
    )

    emit:
    collated = COLLATE.out.primary
    pairs = CONTACTS.out.primary
    duplicates = CONTACTS.out.duplicates
    unmapped = CONTACTS.out.unmapped
    stats = CONTACTS.out.stats
    contacts = CONTACTS.out.contacts
    bins = CONTACTS.out.bins
    results = CONTACTS.out.results
    versions = COLLATE.out.version.mix(CONTACTS.out.version)
}
