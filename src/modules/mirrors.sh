known_mirrors() {
    local path=$1 region=$2
    case $path in
        debian) echo https://deb.debian.org/debian ;;
        ubuntu) echo https://archive.ubuntu.com/ubuntu ;;
        ubuntu-ports) echo https://ports.ubuntu.com/ubuntu-ports ;;
        *) return 1 ;;
    esac
    echo "https://mirrors.edge.kernel.org/$path"
    if [[ $region == iran ]]; then
        echo "https://mirror.arvancloud.ir/$path"
        echo "https://mirror.iranserver.com/$path"
    fi
}

verify_release() {
    local key=$1 input=$2 out=$3
    if command -v gpgv >/dev/null; then
        gpgv --keyring "$key" --output "$out" "$input" >/dev/null 2>&1
    elif command -v sqv >/dev/null; then
        sqv --keyring "$key" --cleartext --output "$out" "$input" >/dev/null 2>&1
    else return 1; fi
}

release_matches() {
    local file=$1 distro=$2 suite=$3 cpu=$4 now issued expiry
    if [[ $distro == debian ]]; then
        grep -Fxq 'Origin: Debian' "$file" && grep -Fxq "Codename: $suite" "$file" || return 1
    else
        grep -Fxq 'Origin: Ubuntu' "$file" && grep -Fxq "Suite: $suite" "$file" || return 1
    fi
    grep -Eq "^Architectures: .*\\b$cpu\\b" "$file" || return 1
    grep -Eq " main/binary-$cpu/Packages(\\.(xz|gz))?$" "$file" || return 1
    now=$(date +%s)
    issued=$(sed -n 's/^Date: //p' "$file")
    [[ -n $issued ]] || return 1
    issued=$(LC_ALL=C date -ud "$issued" +%s) || return 1
    (( issued <= now+10 )) || return 1
    expiry=$(sed -n 's/^Valid-Until: //p' "$file")
    if [[ -n $expiry ]]; then
        expiry=$(LC_ALL=C date -ud "$expiry" +%s) || return 1
        (( expiry > now )) || return 1
    fi
    # Stable base suites can remain unchanged for months. Check rolling updates separately.
    if [[ $suite == *-updates ]]; then (( now-issued <= 7*86400 )) || return 1; fi
}

probe_mirror() (
    local url=$1 distro=$2 release=$3 cpu=$4 key=$5 tmp suite stats speed=0
    tmp=$(mktemp -d) || return 1
    trap 'rm -rf -- "$tmp"' EXIT
    for suite in "$release" "$release-updates"; do
        stats=$(curl -q -fsSL --proto '=https' --proto-redir '=https' --max-redirs 3 \
            --connect-timeout 5 --max-time 16 --max-filesize 1048576 \
            -w '%{speed_download} %{time_starttransfer}' -o "$tmp/$suite" \
            "$url/dists/$suite/InRelease") || { echo "Unavailable ($suite)"; return 1; }
        if [[ $suite == "$release" ]]; then speed=$stats; fi
        verify_release "$key" "$tmp/$suite" "$tmp/$suite.txt" ||
            { echo "Signature failed ($suite)"; return 1; }
        release_matches "$tmp/$suite.txt" "$distro" "$suite" "$cpu" ||
            { echo "Stale or incompatible ($suite)"; return 1; }
    done
    printf '%s\n' "$speed"
)

# Only rewrite simple, known main-archive entries. Leave other stanzas intact.
render_sources() {
    local file=$1 url=$2 path=$3 code=$4
    # Skip non-standard files rather than changing even a final missing newline.
    if [[ -s $file && -n $(tail -c1 "$file") ]]; then cat "$file"; return; fi
    awk -v url="$url" -v path="$path" -v code="$code" '
    function known(u) {
        sub(/^https?:\/\//,"",u); sub(/\/$/,"",u)
        if (u=="mirror.arvancloud.ir/"path || u=="mirror.iranserver.com/"path || u=="mirrors.edge.kernel.org/"path) return 1
        if (path=="ubuntu" && u=="mirror.math.princeton.edu/pub/ubuntu") return 1
        if (path=="ubuntu") return u ~ /^([a-z][a-z]\.)?archive\.ubuntu\.com\/ubuntu$/
        if (path=="ubuntu-ports") return u=="ports.ubuntu.com/ubuntu-ports"
        return path=="debian" && u=="deb.debian.org/debian"
    }
    function allowed(s) {return s==code || s==code"-updates" || s==code"-backports"}
    function flush(  i) {
        if (uri && lines[uri]!="URIs: "url && valid && suites && !blocked) lines[uri]="URIs: "url
        for(i=1;i<=n;i++) print lines[i]
        n=uri=valid=suites=blocked=0
    }
    FILENAME ~ /\.sources$/ {
        if (!NF) {flush(); print; next}
        lines[++n]=$0
        if ($0 ~ /^[[:space:]]/ || tolower($0) ~ /^enabled:[[:space:]]*no/) blocked=1
        if (tolower($1)=="uris:") {
            if(uri) blocked=1
            uri=n; valid=(NF==2 && known($2))
        }
        if (tolower($1)=="suites:") {
            for(i=2;i<=NF;i++) {suites++; if(!allowed($i)) blocked=1}
        }
        next
    }
    {
        if ($1 ~ /^deb(-src)?$/) {
            k=2
            if ($k ~ /^\[/) {while(k<=NF && $k !~ /\]$/) k++; k++}
            if (k<NF && $k!=url && known($k) && allowed($(k+1))) $k=url
        }
        print
    }
    END {flush()}' "$file"
}

mirror_change() {
    local url=$1 path=$2 code=$3 approved=$4 file
    if [[ ${5:-} == guided ]]; then
        [[ $url =~ ^https://([A-Za-z0-9-]+\.)+[A-Za-z]{2,63}(/[A-Za-z0-9_-]+)+$ ]] || return 1
    else
        known_mirrors "$path" iran | grep -Fx -- "$url" >/dev/null || return 1
    fi
    for file in /etc/apt/sources.list /etc/apt/sources.list.d/*.{list,sources}; do
        [[ -f $file && ! -L $file ]] || continue
        [[ $'\n'$approved == *$'\n'"$file"$'\n'* ]] || continue
        render_sources "$file" "$url" "$path" "$code" > "$work/rendered"
        if ! cmp -s "$file" "$work/rendered"; then
            save_config "$file"
            publish_config "$file" "$work/rendered"
        fi
    done
    (( ${#files[@]} > 0 )) || { worker_say mirror >&2; return 1; }
    (umask 022; apt-get -o APT::Update::Error-Mode=any -o Acquire::Retries=1 update)
}

mirror_menu() {
    local region path distro release cpu key report='' result rate first best=0 fastest='' number=0 choice url preview='' file
    local -a candidates=() options=(keep "No changes")
    distro=$(os_field ID)
    release=$(os_field VERSION_CODENAME)
    cpu=$(dpkg --print-architecture)
    [[ $release =~ ^[a-z]+$ && $cpu =~ ^(amd64|arm64)$ ]] || return 1
    path=$distro
    if [[ $distro == ubuntu && $cpu == arm64 ]]; then path=ubuntu-ports; fi
    key="/usr/share/keyrings/$distro-archive-keyring.gpg"
    if [[ ! -r $key ]] || ! { command -v gpgv || command -v sqv; } >/dev/null; then
        notice "Install the distribution archive keyring and gpgv or sqv first."; return 1
    fi
    region=$(pick "APT mirrors" "Which candidates?" global International iran "Include Iran") || return 0
    mapfile -t candidates < <(known_mirrors "$path" "$region")
    ui_dialog --scrolltext --msgbox "Test signed $release and updates metadata (2 MiB limit per candidate). Install curl if missing. $(printf '%s\n' "${candidates[@]}")" "$height" "$width" || return 0
    ui_dialog --defaultno --yesno "Start mirror tests?" "$height" "$width" || return 0
    ensure_tool curl curl || return 1
    for url in "${candidates[@]}"; do
        ((number+=1))
        printf 'Checking %s ...\n' "$url"
        if result=$(probe_mirror "$url" "$distro" "$release" "$cpu" "$key"); then
            read -r rate first <<<"$result"
            rate=${rate%%.*}
            if (( rate > best )); then best=$rate; fastest=$number; fi
            result="$((rate/1024)) KiB/s, first byte ${first}s"
            options+=("$number" "${url#https://}")
        fi
        report+="$number ${url#https://}"$'\n'"$result"$'\n'
    done
    notice "${report}Fastest valid sample: ${fastest:-none}"
    [[ -n $fastest ]] || return 1
    choice=$(pick "Verified archives" "Fastest: $fastest" "${options[@]}") || return 0
    [[ $choice != keep ]] || return 0
    url=${candidates[choice-1]}
    for file in /etc/apt/sources.list /etc/apt/sources.list.d/*.{list,sources}; do
        [[ -f $file && ! -L $file && -r $file ]] || continue
        if ! render_sources "$file" "$url" "$path" "$release" | cmp -s "$file" -; then
            preview+="$file"$'\n'
        fi
    done
    [[ -n $preview ]] || { notice "No eligible changes. Custom and mixed security stanzas are preserved."; return 0; }
    confirm_change "Use $url for eligible $release entries and refresh APT? Security entries stay unchanged. Files: $preview" || return 0
    apply_change mirror "$url" "$path" "$release" "$preview"
}
