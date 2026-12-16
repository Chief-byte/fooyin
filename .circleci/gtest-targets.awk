# Prints "<test source file>\t<gtest binary target>" for each fooyin_add_test()
# call in tests/CMakeLists.txt. The first .cpp argument that is a path relative
# to tests/ (i.e. does not use a CMake variable) is the test's own source file.
{
    line = $0
    sub(/#.*/, "", line)
    text = text " " line
}
END {
    while (match(text, /fooyin_add_test[[:space:]]*\(/)) {
        rest = substr(text, RSTART + RLENGTH)
        depth = 1
        i = 1
        n = length(rest)
        while (i <= n && depth > 0) {
            c = substr(rest, i, 1)
            if (c == "(") {
                depth++
            } else if (c == ")") {
                depth--
            }
            i++
        }
        if (depth != 0) {
            break
        }
        call = substr(rest, 1, i - 2)
        text = substr(rest, i)

        nt = split(call, tok, /[[:space:]]+/)
        idx = 1
        while (idx <= nt && tok[idx] == "") {
            idx++
        }
        target = tok[idx]
        idx++
        source = ""
        for (; idx <= nt; idx++) {
            t = tok[idx]
            if (t ~ /\.cpp$/ && t !~ /\$/) {
                source = t
                break
            }
        }
        if (target != "" && source != "") {
            sub(/^\.\//, "", source)
            print "tests/" source "\t" target
        }
    }
}
