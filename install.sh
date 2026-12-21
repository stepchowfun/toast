#!/usr/bin/env sh

# This installer script supports Linux and macOS machines running on AArch64 or x86-64.

# Usage examples:
#   ./install.sh
#   VERSION=x.y.z ./install.sh
#   PREFIX=/usr/local/bin ./install.sh

# We wrap everything in parentheses to prevent the shell from executing only a prefix of the script
# if the download is interrupted.
(
  # Put the manual where man searches for pages associated with the binary directory.
  BIN_DIRECTORY=$(dirname "${PREFIX:-/usr/local/bin}/toast")
  BIN_DESTINATION="$BIN_DIRECTORY/toast"
  case "$BIN_DIRECTORY" in
    bin | */bin) MAN_DIRECTORY="$(dirname "$BIN_DIRECTORY")/share/man/man1" ;;
    *) MAN_DIRECTORY="$BIN_DIRECTORY/man/man1" ;;
  esac
  MAN_DESTINATION="$MAN_DIRECTORY/toast.1"

  # Determine which binary to download.
  BIN_FILENAME=''
  if uname -a | grep -qi 'x86_64.*GNU/Linux'; then
    echo 'x86-64 GNU Linux detected.'
    BIN_FILENAME=toast-x86_64-unknown-linux-gnu
  elif uname -a | grep -qi 'x86_64.*Linux'; then
    echo 'x86-64 non-GNU Linux detected.'
    BIN_FILENAME=toast-x86_64-unknown-linux-musl
  elif uname -a | grep -qi 'aarch64.*GNU/Linux'; then
    echo 'AArch64 GNU Linux detected.'
    BIN_FILENAME=toast-aarch64-unknown-linux-gnu
  elif uname -a | grep -qi 'aarch64.*Linux'; then
    echo 'AArch64 non-GNU Linux detected.'
    BIN_FILENAME=toast-aarch64-unknown-linux-musl
  elif uname -a | grep -qi 'Darwin.*x86_64'; then
    echo 'x86-64 macOS detected.'
    BIN_FILENAME=toast-x86_64-apple-darwin
  elif uname -a | grep -qi 'Darwin.*arm64'; then
    echo 'AArch64 macOS detected.'
    BIN_FILENAME=toast-aarch64-apple-darwin
  fi

  # Report installation errors.
  fail() {
    echo "$1" >&2
    exit 1
  }

  # Try the current user's permissions before asking sudo to retry.
  sudo_if_needed() {
    "$@" 2> /dev/null || sudo "$@"
  }

  # Fail if there is no pre-built binary for this platform.
  if [ -z "$BIN_FILENAME" ]; then
    fail 'Unfortunately, there is no pre-built binary for this platform.'
  fi

  # Stage the downloads and clean up on exit.
  TEMPDIR=$(mktemp -d /tmp/toast.XXXXXXXX) || fail 'Unable to create a temporary directory.'
  trap 'rm -rf "$TEMPDIR"' EXIT
  BIN_SOURCE="$TEMPDIR/$BIN_FILENAME"
  MAN_SOURCE="$TEMPDIR/toast.1"

  # Download the requested version, or the latest published version by default.
  if [ -n "${VERSION:-}" ]; then
    RELEASE_URL="https://github.com/stepchowfun/toast/releases/download/v$VERSION"
  else
    RELEASE_URL='https://github.com/stepchowfun/toast/releases/latest/download'
  fi
  curl "$RELEASE_URL/$BIN_FILENAME" -o "$BIN_SOURCE" -LSf || fail 'There was an error downloading the binary.'

  # Use the repository page while v0.48.1 is the latest release. Older pinned versions have no page.
  if ! MAN_STATUS=$(curl "$RELEASE_URL/toast.1" -o "$MAN_SOURCE" -Lsf -w '%{http_code}'); then
    case "${VERSION:-}:$MAN_STATUS" in
      :404 | 0.48.1:404)
        curl 'https://raw.githubusercontent.com/stepchowfun/toast/main/man/toast.1' \
          -o "$MAN_SOURCE" -LSf || fail 'There was an error downloading the manual page.'
        ;;
      *:404) MAN_SOURCE='' ;;
      *) fail "Unable to download the manual page from $RELEASE_URL/toast.1." ;;
    esac
  fi

  # Make it executable.
  chmod a+x "$BIN_SOURCE" || fail 'There was an error setting the permissions for the binary.'

  # Make new installation directories traversable and preserve the modes of existing directories.
  (umask 022 && sudo_if_needed mkdir -p "$BIN_DIRECTORY") ||
    fail "Unable to create the binary directory at $BIN_DIRECTORY."
  if [ -n "$MAN_SOURCE" ]; then
    (umask 022 && sudo_if_needed mkdir -p "$MAN_DIRECTORY") ||
      fail "Unable to create the manual directory at $MAN_DIRECTORY."
  fi

  # Install the binary and the non-executable manual page.
  sudo_if_needed mv -f "$BIN_SOURCE" "$BIN_DESTINATION" ||
    fail "Unable to install the binary at $BIN_DESTINATION."
  if [ -n "$MAN_SOURCE" ]; then
    sudo_if_needed install -m 0644 "$MAN_SOURCE" "$MAN_DIRECTORY/" ||
      fail "Unable to install the manual page at $MAN_DESTINATION."
  fi

  # If SELinux is installed, apply the default security context to the installed files.
  if command -v restorecon > /dev/null 2>&1; then
    set -- "$BIN_DESTINATION"
    if [ -n "$MAN_SOURCE" ]; then
      set -- "$@" "$MAN_DESTINATION"
    fi
    sudo_if_needed restorecon "$@" || fail 'Failed to set SELinux attributes on the installed files.'
  fi

  # Let the user know if the installation was successful.
  "$BIN_DESTINATION" --version || fail 'There was an error installing the binary.'
)
