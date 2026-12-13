#!/bin/bash

[[ -z "${XDG_DATA_HOME}" ]] && XDG_DATA_HOME="${HOME}/.local/share"

INSTALL_DIR="${XDG_DATA_HOME}/aseprite"
BINARY_DIR="${HOME}/.local/bin"
LAUNCHER_DIR="${XDG_DATA_HOME}/applications"

SIGNATURE_FILE="${INSTALL_DIR}/compile-aseprite-linux"
BINARY_FILE="${BINARY_DIR}/aseprite"
LAUNCHER_FILE="${LAUNCHER_DIR}/aseprite.desktop"
ICON_FILE="${INSTALL_DIR}/data/icons/ase256.png"

if [[ -f "${SIGNATURE_FILE}" ]] ; then
    read -e -p "Aseprite already installed. Update? (y/N): " choice
    [[ "${choice}" == [Yy]* ]] \
        || exit 0
else
    [[ -d "${INSTALL_DIR}" ]] \
        && { echo "Aseprite already installed to '${INSTALL_DIR}'. Aborting" >&2 ; exit 1 ; }
    { [[ -f "${LAUNCHER_FILE}" ]] || [[ -f "${BINARY_FILE}" ]] ; } \
        && { echo "Other aseprite data already installed to home directory. Aborting" >&2 ; exit 1 ; }
fi

if [[ -z "${TESTING}" ]] ; then
    WORK_DIR=$(mktemp -d -t 'compile-aseprite-linux-XXXXX') \
        || { echo "Unable to create temp folder" >&2 ; exit 1 ; }
else
    WORK_DIR='compile-aseprite-linux-testing'
    mkdir -p "${WORK_DIR}"
fi
WORK_DIR="$(realpath "${WORK_DIR}")"

cleanup() {
    code=$?
    echo "Cleaning up."
    pushd -0 >/dev/null
    dirs -c
    if [[ -z "${TESTING}" ]] ; then
        rm -rf "${WORK_DIR}"
    fi
    exit "${code}"
}

trap "cleanup" EXIT

pushd "${WORK_DIR}" > /dev/null

# Download latest version of aseprite
# SOURCE_CODE is a link like https://github.com/aseprite/aseprite/releases/download/vX.X.X.X/Aseprite-vX.X.X.X-Source.zip
SOURCE_CODE=$(curl -s "https://api.github.com/repos/aseprite/aseprite/releases/latest" | awk '/browser_download_url/ {print $2}' | tr -d \")

wget -q $SOURCE_CODE \
    || { echo "Unable to download the latest version of Aseprite." >&2 ; exit 1 ; }
echo "Aseprite downloaded from: ${SOURCE_CODE}"

# FILE is a filename like Aseprite-vX.X.X.X-Source.zip
FILE=$(echo $SOURCE_CODE | awk -F/ '{print $NF}')

# Unzip the source code
unzip -q $FILE -d aseprite \
    || { echo "Unable to decompress the source code, make sure you have the unzip package installed." >&2 ; exit 1 ; }
echo "${FILE} decompresed."

# Check distro
os_name=$(grep 'NAME=' /etc/os-release | head -n 1 | sed 's/NAME=//' | tr -d '"')
os_variant=$(grep '^VARIANT_ID=' /etc/os-release --max-count 1 | cut -c12-)

# Check for atomic distros
case "$os_variant" in
    'kinoite' | 'silverblue' | "sway-atomic" | "budgie-atomic" | "cosmic-atomic")
        echo "You are using an atomic distro. Please install DistroBox and run the script inside a container."
        os_name='unsupported'
        ;;
esac

# Assign package manager to a variable
if [[ "$os_name" == *"Fedora"* ]] || [[ $os_name == *"Nobara"* ]]; then
    package_man="dnf"
elif [[ $os_name == *"Debian"* ]] || [[ $os_name == *"Ubuntu"* ]] || [[ $os_name == *"Mint"* ]]; then
    package_man="apt"
elif [[ $os_name == *"Arch"* ]] || [[ $os_name == *"Manjaro"* ]] || [[ $os_name == *"Cachy"* ]]; then
    package_man="pacman"
else
    echo "Unsupported distro! Currently it supports apt, dnf, and pacman."
    echo "You can manually override this by downloading this script and running it with 'chmod +x compile.sh' and then 'PACKAGE_MANAGER=apt ./compile.sh.'"
    echo "You can also open an issue ticket if your package manager isn't here."
    echo "Stopped installation!"
    exit 1
fi

# User override for package manager
if [[ "$PACKAGE_MANAGER" != "" ]] ; then
    package_man="$PACKAGE_MANAGER"
fi

echo "Enter sudo password to install dependencies. This is also a good time to plug in your computer, since compiling will take a long time."

# Install dependencies
if [[ $package_man == "dnf" ]]; then
    cat aseprite/INSTALL.md | grep -m1 "sudo dnf install" | bash 
elif [[ $package_man == "apt" ]]; then
    cat aseprite/INSTALL.md | grep -m1 "sudo apt-get install" | bash
elif [[ $package_man == "pacman" ]]; then
    deps=$(cat aseprite/INSTALL.md | grep -m1 "sudo pacman -S")
    deps=${deps/-S/-S --needed --noconfirm} 
    bash -c "$deps"

fi

[[ $? == 0 ]] \
    || { echo "Failed to install dependencies." >&2 ; exit 1 ; }

pushd aseprite > /dev/null

# Compile Aseprite with the provided build.sh script in the source code
./build.sh --auto --norun \
    || { echo "Compilation failed." >&2 ; exit 1 ; }

popd > /dev/null

rm -rf "${INSTALL_DIR}" \
    || { echo "Unable to clean up old install." >&2 ; exit 1 ; }
mkdir -p "${INSTALL_DIR}" "${BINARY_DIR}" "${LAUNCHER_DIR}" \
    || { echo "Unable to create install folder." >&2 ; exit 1 ; }

{ mv aseprite/build/bin/* "${INSTALL_DIR}" \
    && touch "${SIGNATURE_FILE}" \
    && ln -sf "${INSTALL_DIR}/aseprite" "${BINARY_FILE}" \
    && cp -f "${WORK_DIR}/aseprite/src/desktop/linux/aseprite.desktop" "${LAUNCHER_FILE}" \
; } || { echo "Failed to complete install." >&2 ; exit 1 ; }

# Replace the values on the .desktop file to the correct ones
sed -i "s|$(grep -m1 TryExec= "${LAUNCHER_FILE}")|TryExec=$BINARY_FILE|g" "${LAUNCHER_FILE}"
sed -i "s|$(grep -m1 Exec= "${LAUNCHER_FILE}")|Exec=$BINARY_FILE %U|g" "${LAUNCHER_FILE}"
sed -i "s|$(grep -m1 Icon= "${LAUNCHER_FILE}")|Icon=$ICON_FILE|g" "${LAUNCHER_FILE}"

echo "Done compiling!"
echo "The executable is stored in '${INSTALL_DIR}'. Have fun!"
echo "You can run Aseprite from your desktop environment now!"
