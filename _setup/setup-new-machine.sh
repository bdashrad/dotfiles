#!/usr/bin/env bash

# Get the absolute path of the current script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
echo "SCRIPT_DIR: ${SCRIPT_DIR}"
# stow and the ./_setup, ./_tools paths below expect the repo root (~/.dotfiles) as the working directory
cd "${SCRIPT_DIR}/.." || exit 1

if [[ -f "${SCRIPT_DIR}/../bash/.utils.sh" ]]; then
  echo "found .utils.sh"
  source "${SCRIPT_DIR}/../bash/.utils.sh"
else
  echo "Could not find .utils.sh in ${SCRIPT_DIR}/../bash/.utils.sh"
  exit 1
fi

# Homebrew's bin goes first so the Brewfiles' `go` entries find Homebrew's go: brew scrubs PATH, so the
# asdf shim, which needs asdf on PATH, fails on reruns once asdf manages go
brew_bundle() {
  PATH="${HOMEBREW_PREFIX}/bin:${PATH}" brew bundle "$@"
}

# roles accepted below go into the global Brewfile (see bin/brew-roles)
ROLES=()

# create XDG directories
mkdir -p "${HOME}"/{.config,.cache,.local/{bin,share,state}}

# Ask for the administrator password upfront
title "Ask for sudo access at start"
sudo -v
# keep sudo alive through long brew bundle runs; the trap stops the loop when this script exits, and the
# loop also exits on its own if this script is gone (e.g. killed before the trap could run)
while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done 2> /dev/null &
SUDO_KEEPALIVE_PID=$!
trap 'kill "${SUDO_KEEPALIVE_PID}" 2> /dev/null' EXIT

if [[ "$(uname)" == "Darwin" ]]; then
  title "Setting initial path."
  if [[ "$(arch)" == "arm64" ]]; then
    export HOMEBREW_PREFIX="/opt/homebrew"
  else
    export HOMEBREW_PREFIX="/usr/local"
  fi

  # update osx
  title "Run softwareupdate."
  sudo softwareupdate -i -a

  ### XCode Command Line Tools
  #      thx https://github.com/alrra/dotfiles/blob/ff123ca9b9b/os/os_x/installs/install_xcode.sh

  title "Check for XCode command line tools"
  if ! xcode-select --print-path &> /dev/null; then

      # Prompt user to install the XCode Command Line Tools
      xcode-select --install &> /dev/null

      # - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

      # Wait until the XCode Command Line Tools are installed
      until xcode-select --print-path &> /dev/null; do
          sleep 5
      done

      print_result $? 'Install XCode Command Line Tools'


      # - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

      # Prompt user to agree to the terms of the Xcode license
      # https://github.com/alrra/dotfiles/issues/10

      # sudo xcodebuild -license
      # print_result $? 'Agree with the XCode Command Line Tools licence'

  fi
  ###

  # install homebrew
  title "Install Homebrew"
  if [[ ! -x "${HOMEBREW_PREFIX}/bin/brew" ]]; then
    echo "  Installing Homebrew for you."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/master/install.sh)"
    # the installer doesn't put brew on this shell's PATH
    eval "$("${HOMEBREW_PREFIX}/bin/brew" shellenv)"
    brew doctor
  fi

  # source brew shell environment
  eval "$("${HOMEBREW_PREFIX}/bin/brew" shellenv)"

  title "Use Touch ID for sudo."
  sudo ./_setup/touchid_sudo.sh || echo "Configuring sudo failed!"

  # set a stable hostname (used by atuin, etc.). With HostName unset, `hostname` comes from DHCP or
  # reverse DNS, or falls back to LocalHostName.local, so it changes with the network. Set all three so
  # the Sharing name, the Bonjour name, and `hostname` match; use letters, digits, and hyphens only
  title "Set a stable hostname."
  CURRENT_HOSTNAME="$(scutil --get HostName 2> /dev/null || scutil --get LocalHostName)"
  echo "Current hostname: ${CURRENT_HOSTNAME}"
  if confirm "Set a static hostname with scutil? [y/N] "; then
    read -r -p "Hostname [${CURRENT_HOSTNAME}]: " NEW_HOSTNAME
    for name in ComputerName LocalHostName HostName; do
      sudo scutil --set "${name}" "${NEW_HOSTNAME:-${CURRENT_HOSTNAME}}"
    done
  fi

  # mas can't sign in or check sign-in status, so pause here; without it only the mas entries fail
  title "Sign in to the App Store"
  open -a "App Store"
  read -r -p "Sign in to the App Store (needed for mas apps), then press Enter to continue... "

  # install brew apps
  title "Installing brew apps..."
  brew_bundle --file "${SCRIPT_DIR}/Brewfile"

  # Ensure Brew Bash is a valid shell option, then make it the login shell
  BASHPATH="${HOMEBREW_PREFIX}/bin/bash"
  if ! grep -qx "${BASHPATH}" /etc/shells; then
    title "Adding Homebrew Bash to list of allowed shells."
    echo "${BASHPATH}" | sudo tee -a /etc/shells > /dev/null
  fi

  if [[ "$(dscl . -read "/Users/${USER}" UserShell | awk '{ print $2 }')" != "${BASHPATH}" ]]; then
    title "Changing to homebrew bash"
    chsh -s "${BASHPATH}" # will set for current user only.
  fi
  "${BASHPATH}" --version | head -1 # should be 5.x, not the macOS 3.2.x

  # add symlink to iCloud drive
  title "Add symlink ~/icloud for iCloud drive"
  if confirm "Are you signed into iCloud? [y/N] "; then
    ln -sfn "${HOME}/Library/Mobile Documents/com~apple~CloudDocs/" "${HOME}/icloud"
  else
    echo "After you sign into iCloud you can manually create the symlink to \`${HOME}/Library/Mobile Documents/com~apple~CloudDocs/\`"
  fi

  if confirm "Install work applications? [y/N] "; then
    title "Install brew work.Brewfile"
    brew_bundle install --file "${SCRIPT_DIR}/work.Brewfile"
    ROLES+=(work)
  else
    echo "Not installing, review \`./_setup/work.Brewfile\` to see if there is anything you want from there."
  fi

  if confirm "Install home applications? [y/N] "; then
    title "Install brew home.Brewfile"
    brew_bundle install --file "${SCRIPT_DIR}/home.Brewfile"
    ROLES+=(home)
  else
    echo "Not installing, review \`./_setup/home.Brewfile\` to see if there is anything you want from there."
  fi

  # mas needs an App Store sign-in, and each app must already be owned by that Apple ID
  if confirm "Install Safari extensions? [y/N] "; then
    title "Install brew safari.Brewfile"
    brew_bundle install --file "${SCRIPT_DIR}/safari.Brewfile"
    ROLES+=(safari)
  else
    echo "Not installing, review \`./_setup/safari.Brewfile\` to see if there is anything you want from there."
  fi

  if confirm "Configure macOS defaults? [y/N] "; then
    title "Configuring macOS defaults."
    ./_setup/osx.sh
  else
    echo "Not configuring defaults, review \`./_setup/osx.sh\` for any settings you want to configure"
  fi

  # gpg
  title "Configuring and restarting gpg-agent."
  mkdir -p "${HOME}/.gnupg" && chmod 700 "${HOME}/.gnupg"
  "${HOMEBREW_PREFIX}/bin/gsed" "s@HOMEBREW_PREFIX@${HOMEBREW_PREFIX}@g" gnupg/gpg-agent.conf > ~/.gnupg/gpg-agent.conf
  gpgconf --kill gpg-agent
  # GitHub's web-flow key, so `git log --show-signature` can verify commits made on github.com
  curl -fsSL https://github.com/web-flow.gpg | gpg --import

  # iterm2
  title "Configuring iterm2."

  # Iterm: Configure to use preferences in dotfiles directory
  defaults write com.googlecode.iterm2 LoadPrefsFromCustomFolder -bool true
  defaults write com.googlecode.iterm2 PrefsCustomFolder -string "${HOME}/prefs"

  # zoom: join meetings with video off
  defaults write us.zoom.config ZDisableVideo 1
  sudo defaults -currentHost write us.zoom.config ZDisableVideo 1
fi

# ssh stuff
title "Set up .ssh directory"
# create config.d first so stow links its files instead of folding it into the repo
mkdir -p "${HOME}"/.ssh/{control,config.d}
stow ssh
[[ ! -f "${HOME}/.ssh/authorized_keys" ]] && \
  curl -o "${HOME}/.ssh/authorized_keys" https://github.com/bdashrad.keys

# setup lazy loading for homebrew bash completions: formulae with modern completions already land in
# bash-completion's own dir, this exposes the legacy etc/bash_completion.d ones (see bash/.completion)
mkdir -p "${HOME}/.local/share/bash-completion"
# -n replaces an existing link instead of creating a self-loop inside etc/bash_completion.d
ln -sfn "${HOMEBREW_PREFIX}/etc/bash_completion.d" "${HOME}/.local/share/bash-completion/completions"
./_tools/bun-completion-patch.sh


title "Stow dotfiles"
# create these first so stow links their files instead of folding the whole dir into the repo,
# otherwise tools write credentials and runtime state into ~/.dotfiles
mkdir -p "${HOME}"/{bin,prefs,.agents/skills,.claude,.codex,.colima,.docker,.terraform.d/plugin-cache}
mkdir -p "${HOME}"/.config/{gcloud,homebrew,iterm2}
# stow every package, even for tools that aren't installed; their config sits unused until they are.
# one at a time, since a conflict aborts the whole stow command
packages=(agents asdf atuin bash blesh btop claude codex colima docker gcloud git golang linters nodejs powerline-go
  ruby screen terraform tmux vim)
if [[ "$(uname)" == "Darwin" ]]; then
  packages+=(iterm2 rectangle)
fi
STOW_FAILED=()
for pkg in "${packages[@]}"; do
  stow "${pkg}" || STOW_FAILED+=("${pkg}")
done
stow -t "${HOME}/bin/" bin || STOW_FAILED+=(bin)
# ble.sh needs the BSD stty, not the coreutils one from gnubin; absolute
# symlinks can't be stowed, so link it directly
ln -sfn /bin/stty "${HOME}/bin/stty"
# blesh only stows the config; install ble.sh itself
./_setup/install-ble.sh

title "Configure dotfiles repo git filters and hooks"
./_setup/repo-setup.sh

if confirm "Install cloud / IaC tools (cloud-iac.Brewfile)? [y/N] "; then
  if command -v brew &> /dev/null; then
    brew_bundle install --file "${SCRIPT_DIR}/cloud-iac.Brewfile"
    ROLES+=(cloud-iac)
    # gcloud comes from the cask and updates with `gcloud components update`
    if command -v gcloud &> /dev/null; then
      components=()
      while read -r c; do components+=("${c}"); done < "${SCRIPT_DIR}/../gcloud/.config/gcloud/.default-cloud-sdk-components"
      gcloud components install --quiet "${components[@]}"
    fi
  fi
fi

if confirm "Install container tools (containers.Brewfile)? [y/N] "; then
  if command -v brew &> /dev/null; then
    brew_bundle install --file "${SCRIPT_DIR}/containers.Brewfile"
    ROLES+=(containers)
  fi
fi

if confirm "Install Kubernetes tools (kubernetes.Brewfile)? [y/N] "; then
  if command -v brew &> /dev/null; then
    # the Brewfile's krew plugins need krew and its plugin index first
    brew install krew && kubectl-krew update
    brew_bundle install --file "${SCRIPT_DIR}/kubernetes.Brewfile"
    ROLES+=(kubernetes)
  fi
fi

title "Write the global Brewfile"
# add, not set, so a rerun that skips a role doesn't drop it; `brew-roles remove` drops one
./bin/brew-roles add "${ROLES[@]+"${ROLES[@]}"}"

title "Install asdf plugins and tools"
# bootstrap asdf-plugin-manager at the ref and version pinned in the stowed asdf package, then let it
# add every plugin from ~/.plugin-versions and install every tool from ~/.tool-versions
if command -v asdf &> /dev/null; then
  apm_ref="$(awk '$1 == "asdf-plugin-manager" { print $3 }' "${HOME}/.plugin-versions")"
  apm_version="$(awk '$1 == "asdf-plugin-manager" { print $2 }' "${HOME}/.tool-versions")"
  asdf plugin add asdf-plugin-manager https://github.com/asdf-community/asdf-plugin-manager.git
  asdf plugin update asdf-plugin-manager "${apm_ref}"
  asdf install asdf-plugin-manager "${apm_version}"
  (cd "${HOME}" && asdf exec asdf-plugin-manager add-all && asdf install)
else
  echo "asdf not found, skipping plugins; install it with brew and re-run this step."
fi

if confirm "Install GitHub CLI extensions (gh-clone-org, gh-poi)? [y/N] "; then
  title "Installing GitHub CLI extensions."
  ./_setup/gh-cli.sh
else
  echo "Not installing, review \`./_setup/gh-cli.sh\` for the extension list."
fi

if confirm "Configure Claude Code (MCP servers, settings.private.json)? [y/N] "; then
  title "Configuring Claude Code."
  ./_setup/claude-setup.sh
else
  echo "Not configuring, review \`./_setup/claude-setup.sh\` for anything you want to set up."
fi

title "Create code folder"
mkdir -p "${HOME}/code"

# ruby itself comes from asdf (.tool-versions); bundler ships with it
if confirm "Install ruby gems from the Gemfile? [y/N] "; then
  title "Installing ruby gems"
  if command -v asdf &> /dev/null; then
    asdf exec bundle install
  else
    echo "asdf not found; install ruby with asdf, then run \`bundle install\` here."
  fi
else
  echo "Review \`Gemfile\` for uninstalled ruby gems."
fi

# setup cpan
cpan local::lib

if (( ${#STOW_FAILED[@]} )); then
  echo "These packages didn't stow, most likely because of existing files; preview with \`stow -n -v <pkg>\`:"
  echo "  ${STOW_FAILED[*]}"
fi
