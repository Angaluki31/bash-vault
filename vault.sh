#!/bin/bash
# vault: a small encrypted password manager (learning project)

vault="${VAULT_FILE:-$HOME/.vault.enc}"
magic="VAULTv1"
clip_seconds=15
iter=200000

usage() {
    cat << 'EOF'
Usage:
    vault.sh init                       create a new vault
    vault.sh add <name> [username]      add a login (leave the password empty to generate one)
    vault.sh get <name> [-s]            copy the password to the clipboard (-s shows it)
    vault.sh list                       list names and usernames
    vault.sh rm <name>                  delete a login
    vault.sh gen [length]               generate a random password
    vault.sh change-master              change the master password
EOF
    exit 1
}

die() {
    echo "Error: $*" >&2
    exit 1 
}

command -v openssl > /dev/null 2>&1 die "openssl was not found"

encrypt() {
    openssl enc -e -aes-256-cbc -pbkdf2 -iter "$iter" -salt -pass env:VAULT_PASS -out "$1" 2>/dev/null
}

decrypt() {
    openssl enc -d -aes-256-cbc -pbkdf2 -iter "$iter" -pass env:VAULT_PASS -in "$vault" 2>/dev/null
}

ask_secret() {
    local value 
    read -rsp "$1" value
    echo >&2 
    printf '%s' "$value"
}

set_new_master() {
    local a b 
    a=$(ask_secret "New master password: ")
    [ "${#a}" -ge 8 ] || die "the master password must be atleast 8 characters"
    b=$(ask_secret "Repeat master password: ")
    [ "$a" = "$b" ] || die "the passwords do not match"
    VAULT_PASS="$a"
    export VAULT_PASS
}

unlock() {
    [ -f "$vault" ] || die "no vault yet. Run: bash vault.sh init"

    if [ -z "$VAULT_PASS" ]; then
        VAULT_PASS=$(ask_secret "Master password: ")
        export VAULT_PASS
    fi 

    data=$(decrypt)
    [ "$(printf '%s\n' "$data" | head -1)" = "$magic" ] \
        || die "wrong master password, or the vault is damaged"
}

save() {
    local tmp
    tmp=$(mktemp "$vault.XXXXXX") || die "could not create a temporary file"

    if printf '%s\n' "$data" | encrypt "$tmp"; then 
        mv "$tmp" "$vault"
        chmod 600 "$vault" 2>/dev/null
    else 
        rm -f "$tmp"
        die "could not encrypt the vault"
    fi 
}

generate() {
    local len="${1:-20}"
    { [[ "$len" =~ ^[0-9]+$ ]] && [ "$len" -ge 8 ] && [ "$len" -le 128 ]; } \
        || die "length must be a number from 8 to 128"
    LC_ALL=C tr -dc 'A-Za-z0-9!@#$%^&*_=+' < /dev/urandom | head -c "$len"
}

find_entry() {
    printf '%s\n' "$data" | awk -F'|' -v n="$1" 'NR > 1 && $1 == n { print; exit }'
}

cmd_init() {
    [ -e "$vault" ] && die "a vault already exists at $vault"
    if [ -z "$VAULT_PASS" ]; then 
        set_new_master
    fi 
    data="$magic"
    save 
    echo "Vault created: $vault"
    echo "Remember your master password. It cannot be recovered."
}

cmd_add() {
    local name="$1" user="$2" pass note f 

    [[ "$name" =~ ^[A-Za-z0-9_.-]+$ ]] || die "the name may contain letters, numbers, . - and _ only"
    unlock
    [ -z "$(find_entry "$name")" ] || die "'$name' already exists (remove it first)"

    if [ -z "$user" ]; then 
        read -rp "Username: " user 
    fi 

    pass=$(ask_secret "Password (empty = generate one): ")
    if [ -z "$pass" ]; then 
        pass=$(generate 20)
        echo "Generated a 20-character password."
    fi 

    read -rp "Note (optional): " note 

    for f in "$user" "$pass" "$note"; do 
        [[ "$f" == *"|"* ]] && die "the | character is not allowed"
    done 

    data+=$'\n'"$name|$user|$pass|$note"
    save 
    echo "Saved '$name'"
}

cmd_get() {
    local name="$1" show=false line n user pass note 

    [ "$2" = "-s" ] && show=true
    [ -n "$name" ] || usage 
    unlock

    line=$(find_entry "$name")
    [ -n "$line" ] || die "no entry named '$name'"
    IFS='|' read -r n user pass note <<< "$line"

    echo "Name:     $n"
    echo "Username: $user"
    [ -n "$note" ] && echo "Note:       $note"

    if [ "$show" = true ]; then 
        echo "Password: $pass"
    elif command -v clip > /dev/null 2>&1; then 
        printf '%s' "$pass" | clip 
        echo "Password copied to the clipboard (cleared in ${clip_second}s)."
        env -u VAULT_PASS bash -c "sleep $clip_seconds; printf '' | clip" > /dev/null 2>&1 &
        disown 
    else 
        echo "No clipboard available. Use: get $name -s"
    fi 
}

cmd_list() {
    unlock
    local count 
    count=$(printf '%s\n' "$data" | tail -n +2 | wc -l)

    if [ "$count" -eq 0 ]; then 
        echo "The vault is empty."
        return
    fi 

    printf '%s\n' "$data" | tail -n +2 | awk -F'|' '{ printf "%-24s %s\n", $1, $2 }' | sort 
}

cmd_rm() {
    local name="$1" answer 
    [ -n "$name" ] || usage 
    unlock 
    [ -n "$(find_entry "$name")" ] || die "no entry named '$name'"

    read -rp "Delete '$name'? [y/N] " answer
    if [[ ! "$answer" =~ ^[Yy]$ ]]; then 
        echo "Cancelled"
        return 
    fi 

    data=$(printf '%s\n' "$data" | awk -F'|' -v n="$name" 'NR == 1 || $1 != n')
    save 
    echo "Deleted '$name'"
}

cmd_change_master() {
    unlock
    set_new_master
    save
    echo "Master password changed."
}

[ $# -ge 1 ] || usage 
cmd="$1"
shift 

case "$cmd" in 
    init)               cmd_init ;;
    add)                cmd_add "$@" ;;
    get)                cmd_get "$@" ;;
    list)               cmd_list ;;
    rm)                 cmd_rm "$@" ;;
    gen)                generate "$@"; echo ;;
    change-master)      cmd_change_master ;;
    *)                  usage ;;
esac 