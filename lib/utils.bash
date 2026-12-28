#!/usr/bin/env bash

set -euo pipefail

# TODO: Ensure this is the correct GitHub homepage where releases can be downloaded for <YOUR TOOL>.
GH_REPO="https://git.savannah.gnu.org/git/nano.git"
TOOL_NAME="nano"
TOOL_TEST="nano --version"

fail() {
	echo -e "asdf-$TOOL_NAME: $*"
	exit 1
}

curl_opts=(-fsSL)

sort_versions() {
	sed 'h; s/[+-]/./g; s/.p\([[:digit:]]\)/.z\1/; s/$/.z/; G; s/\n/ /' |
		LC_ALL=C sort -t. -k 1,1 -k 2,2n -k 3,3n -k 4,4n -k 5,5n | awk '{print $2}'
}

list_github_tags() {
	local tags
	if ! tags="$(git ls-remote --tags --refs "$GH_REPO")"; then
		sleep 1
		tags="$(git ls-remote --tags --refs "$GH_REPO")" || return 1
	fi
	printf '%s\n' "$tags" |
		grep -o 'refs/tags/.*' | cut -d/ -f3- |
		sed 's/^v//' # NOTE: You might want to adapt this sed to remove non-version strings from tags
}

list_all_versions() {
	# TODO: Adapt this. By default we simply list the tag names from GitHub releases.
	# Change this function if <YOUR TOOL> has other means of determining installable versions.
	list_github_tags
}

download_release() {
	local version filename version_major_minor url
	version="$1"
	filename="$2"
    version_major_minor="${version%.*}" # Extract major.minor from version

    # If the version is pre-1.0, we might need to adapt the URL
    if [[ "$version_major_minor" == "0."* ]]; then
        version_major_minor="pre-1.0"
    else
        version_major_minor="v${version_major_minor}"
    fi

	url="https://www.nano-editor.org/dist/${version_major_minor}/nano-${version}.tar.gz"

	echo "* Downloading $TOOL_NAME release $version..."
	local rc
	if curl "${curl_opts[@]}" -o "$filename" -C - "$url"; then
		return 0
	else
		rc=$?
	fi
	# Retry transient connection and transfer failures, not HTTP errors such as 404.
	case "$rc" in
		6|7|18|28|35|52|55|56)
			sleep 1
			if curl "${curl_opts[@]}" -o "$filename" -C - "$url"; then
				return 0
			fi
			;;
	esac
	# Fall back to the GNU mirror if the primary site is unavailable.
	local mirror_url="https://ftp.gnu.org/gnu/nano/nano-${version}.tar.gz"
	echo "* Download from $url failed; trying $mirror_url..."
	# Start fresh so a partial download is not resumed from the mirror.
	rm -f "$filename"
	curl "${curl_opts[@]}" -o "$filename" "$mirror_url" || fail "Could not download $url or $mirror_url"
}

install_version() {
	local install_type="$1"
	local version="$2"
	local install_path="${3%/bin}/bin"

	if [ "$install_type" != "version" ]; then
		fail "asdf-$TOOL_NAME supports release installs only"
	fi

	(
		mkdir -p "$install_path"

        source "${BASH_SOURCE[0]%/*}/build.bash"
        check_requirements
        build_nano "$version" "$install_path" "${ASDF_CONCURRENCY:-$(nproc --ignore=2)}" "$ASDF_DOWNLOAD_PATH"

		local tool_cmd
		tool_cmd="$(echo "$TOOL_TEST" | cut -d' ' -f1)"
		test -x "$install_path/$tool_cmd" || fail "Expected $install_path/$tool_cmd to be executable."

		echo "$TOOL_NAME $version installation was successful!"
	) || (
		rm -rf "$install_path"
		fail "An error occurred while installing $TOOL_NAME $version."
	)
}
