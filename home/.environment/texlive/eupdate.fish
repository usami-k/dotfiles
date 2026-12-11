#!/usr/bin/env fish

source (dirname (status filename))/../functions.fish; or exit

# mirror.ctan.org redirects each request to a different mirror, but tlmgr keeps
# the first one for the whole run, so a slow mirror can stall it for hours.
function texlive_responsive_mirror
    set -l tlpdb_path tlpkg/texlive.tlpdb.xz
    for attempt in 1 2 3
        set -l tlpdb_url (command curl --silent --fail --location --max-time 5 \
            --range 0-262143 --output /dev/null --write-out '%{url_effective}' \
            https://mirror.ctan.org/systems/texlive/tlnet/$tlpdb_path)
        and string replace --filter -- /$tlpdb_path '' $tlpdb_url
        and return
    end
    return 1
end

if not type --query tlmgr
    echo 'Skip tlmgr'
    exit 0
end

set -l repository_args
if string match --quiet '*//mirror.ctan.org/*' -- (tlmgr option repository)
    if set -l mirror (texlive_responsive_mirror)
        echo "Using responsive CTAN mirror: $mirror"
        set repository_args --repository $mirror
    else
        echo 'No CTAN mirror answered quickly; letting tlmgr choose'
    end
end

eupdate_run tlmgr update --self --all $repository_args

exit $eupdate_exit_code
