// Named Registry workflows report their emits without invoking the entry output block.
// Copy the same files and task-relative paths as the checkout launcher.
def copyResultPath(source, target) {
    if (source.isDirectory()) {
        java.nio.file.Files.createDirectories(target)
        source.listDirectory().each { member ->
            copyResultPath(member, target.resolve(member.name))
        }
    }
    else {
        java.nio.file.Files.createDirectories(target.parent)
        java.nio.file.Files.copy(source, target, java.nio.file.StandardCopyOption.REPLACE_EXISTING)
    }
}

def resultPathList(paths) {
    return paths instanceof List ? paths : [paths]
}

def publishResultPaths(work, base, directory, paths) {
    def destination = base.resolve(directory).normalize()
    return paths.collect { source ->
        def relative = source.name
        if (source.startsWith(work)) {
            def local = work.relativize(source)
            def offset = local.getName(0).toString() == 'tmp' ? 3 : 2
            if (local.nameCount > offset) {
                relative = local.subpath(offset, local.nameCount).toString()
            }
        }
        def target = destination.resolve(relative)
        copyResultPath(source, target)
        target
    }
}
