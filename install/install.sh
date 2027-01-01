#!/usr/bin/env bash
# Installs the server of Quiet Guest: on Linux, with or without an NVIDIA graphics card, and
# on a Mac. Safe to run again: recordings and settings are kept. See README.md in this folder.
#
#   install.sh             install, update or change the settings
#   install.sh status      what is running
#   install.sh start|stop  recordings and settings are kept
#   install.sh logs [part] what the parts write
#   install.sh compose ... any other command for Docker Compose
#   install.sh uninstall   asks before it deletes anything
#
# Without questions: QUIET_GUEST_YES=1, and the answers as variables, for example
#   QUIET_GUEST_YES=1 HF_TOKEN=... MEETINGS=yes SUMMARIES=no NETWORK=yes PORT=3000 ./install.sh
#
# Written for bash 3.2, which is what a Mac has.
set -euo pipefail

HOME_DIR=${QUIET_GUEST_HOME:-$HOME/quiet-guest}
REPOSITORY=${QUIET_GUEST_REPOSITORY:-tomorrowflow/quiet-guest}
VERSION=${QUIET_GUEST_VERSION:-main}
ENV_FILE=$HOME_DIR/.env

bold() { printf '\n\033[1m%s\033[0m\n' "$*"; }
say() { printf '%s\n' "$*"; }
fail() { printf '\n\033[31m%s\033[0m\n' "$*" >&2; exit 1; }
have() { command -v "$1" > /dev/null 2>&1; }
random() { openssl rand -hex "$1"; }

# The questions are asked on the terminal, because the script itself may come from a pipe.
if [ -z "${QUIET_GUEST_YES:-}" ] && { : < /dev/tty; } 2> /dev/null; then ASK=1; else ASK=; fi

# ask QUESTION DEFAULT: prints the answer
ask() {
	local answer=
	if [ "$ASK" ]; then
		printf '%s%s ' "$1" "${2:+ [$2]}" > /dev/tty
		IFS= read -r answer < /dev/tty || true
	fi
	printf '%s' "${answer:-$2}"
}

# yes QUESTION yes|no
yes() {
	case $(ask "$1 (yes/no)" "$2") in [Yy]*) return 0 ;; *) return 1 ;; esac
}

get() { [ ! -f "$ENV_FILE" ] || sed -n "s/^$1=//p" "$ENV_FILE" | tail -1; }

put() {
	local file
	case $2 in *[$'\n\r$'\"\'\ ]*) fail "This value cannot be used for $1: it has a space, a quote or \$ in it." ;; esac
	file=$(mktemp "$HOME_DIR/.env.XXXXXX") # only readable by the user
	{ [ ! -f "$ENV_FILE" ] || grep -v "^$1=" "$ENV_FILE" || true; echo "$1=$2"; } > "$file"
	mv "$file" "$ENV_FILE"
}

# Keeps what is there. Without some of these keys, the data cannot be read any more.
once() { [ -n "$(get "$1")" ] || put "$1" "$2"; }

# answers TEXT CURL-ARGUMENTS...: whether the text (a pattern) is in what an address answers
answers() {
	local pattern=$1 text
	shift
	text=$(curl -fsS "$@" 2> /dev/null) || return 1
	grep -Eq "$pattern" <<< "$text"
}

compose() {
	# Variables of the shell would win over the file, and names like AWS_ACCESS_KEY_ID are common.
	local clean=() key
	while IFS= read -r key; do clean+=(-u "$key"); done < <(sed -n 's/^\([A-Z_]*\)=.*/\1/p' "$ENV_FILE")
	set -- --project-directory "$HERE" --env-file "$ENV_FILE" "$@"
	[ "$(get MEETINGS)" != yes ] || set -- -f "$HERE/meetings.yml" "$@"
	[ "$(get NVIDIA)" != yes ] || set -- -f "$HERE/nvidia.yml" "$@"
	case $(get OLLAMA_ENDPOINT) in ollama:*) set -- --profile summaries "$@" ;; esac
	env ${clean[@]+"${clean[@]}"} docker compose -f "$HERE/docker-compose.yml" "$@"
}

# ---------------------------------------------------------------- The source

# From the internet, or as part of the Mac app, the script has to fetch the rest first.
find_source() {
	HERE=
	case ${BASH_SOURCE[0]:-} in
		*/*) HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) ;;
		?*) [ ! -f "${BASH_SOURCE[0]}" ] || HERE=$PWD ;;
	esac
	[ -z "$HERE" ] || [ ! -f "$HERE/../transcription-api/main.py" ] || return 0
	HERE=
}

download() {
	bold "Downloading Quiet Guest"
	mkdir -p "$HOME_DIR"
	rm -rf "$HOME_DIR/source.new"
	mkdir "$HOME_DIR/source.new"
	curl -fsSL "https://github.com/$REPOSITORY/archive/$VERSION.tar.gz" | tar -xz --strip-components 1 -C "$HOME_DIR/source.new" \
		|| fail "The download did not work. Check the internet connection and try again."
	[ -f "$HOME_DIR/source.new/install/install.sh" ] || fail "This version of Quiet Guest has no installer."
	rm -rf "$HOME_DIR/source"
	mv "$HOME_DIR/source.new" "$HOME_DIR/source"
	HERE=$HOME_DIR/source/install
}

# ---------------------------------------------------------------- Checks

check_docker() {
	bold "Checking this computer"
	if ! have curl || ! have openssl; then fail "curl and openssl are needed. Install them and start this again."; fi
	if ! have docker; then
		[ "$(uname)" != Darwin ] || fail "Docker Desktop is missing. Install it from https://www.docker.com/products/docker-desktop/, open it once and start this again."
		fail "Docker is missing. Install it as described on https://docs.docker.com/engine/install/ and start this again."
	fi
	if ! docker info > /dev/null 2>&1; then
		if [ "$(uname)" = Darwin ] && [ -d /Applications/Docker.app ]; then
			say "Starting Docker..."
			open -ga Docker
			local i=0
			until docker info > /dev/null 2>&1; do
				i=$((i + 1))
				[ $i -lt 90 ] || fail "Docker did not start. Open Docker Desktop, see what it says and start this again."
				sleep 2
			done
		else
			fail "Docker does not answer. Start it, or allow your user to use it (sudo usermod -aG docker \"\$USER\", then log in again)."
		fi
	fi
	docker compose version > /dev/null 2>&1 || fail "Docker Compose is missing, see https://docs.docker.com/compose/install/"

	local memory
	memory=$(($(docker info --format '{{.MemTotal}}') / 1000000000))
	say "Docker works and may use $memory GB of memory."
	[ $memory -ge 8 ] || say "That is little. 8 GB or more are better, on a Mac under Settings > Resources in Docker Desktop."
	local free
	free=$(($(df -Pk "$HOME" | awk 'NR == 2 {print $4}') / 1000000))
	[ $free -ge 40 ] || say "Only $free GB of disk space are free. Quiet Guest and its models need about 40 GB."

	if [ "$(uname)" = Linux ] && have nvidia-smi && nvidia-smi > /dev/null 2>&1; then
		say "Found an NVIDIA graphics card: $(nvidia-smi --query-gpu=name --format=csv,noheader | head -1)"
		docker pull -q ubuntu:22.04 > /dev/null || fail "Docker cannot download anything. Check the internet connection."
		docker run --rm --gpus all ubuntu:22.04 nvidia-smi > /dev/null 2>&1 \
			|| fail "Docker cannot use the graphics card yet. Install the NVIDIA Container Toolkit (https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html), restart Docker and start this again."
		put NVIDIA yes
	else
		say "Transcribing on the processor, which is slower than on an NVIDIA graphics card."
		put NVIDIA no
	fi
}

ours() { [ -n "$(compose ps -q web 2> /dev/null)" ]; }

in_use() { (exec 3<> "/dev/tcp/127.0.0.1/$1") 2> /dev/null; }

# Restarting the parts would cut off a meeting.
check_recording() {
	ours || return 0
	if answers '"phase":"(joining|waiting|recording|finishing)"' -m 5 "http://localhost:$(get PORT)/api/meetings"; then
		fail "A meeting is being recorded right now. Start this again when it is over."
	fi
}

# ---------------------------------------------------------------- Questions

choose_address() {
	local port network default
	port=${PORT:-$(get PORT)}
	port=${port:-3000}
	if ! ours; then
		while in_use "$port"; do
			say "Port $port is already used by another program, maybe an earlier Quiet Guest."
			[ "$ASK" ] || fail "Choose another one with PORT=..."
			port=$(ask "Which port should Quiet Guest use?" $((port + 100)))
		done
	fi
	case $port in '' | *[!0-9]*) fail "$port is not a port." ;; esac
	put PORT "$port"

	default=no
	[ "$(get BIND)" != 0.0.0.0 ] || default=yes
	say ""
	say "Quiet Guest has no user accounts: whoever can open it sees all recordings."
	if [ -n "${NETWORK:-}" ]; then network=$NETWORK; elif yes "Should other computers in your network be able to open it?" $default; then network=yes; else network=no; fi
	if [ "$network" = yes ]; then put BIND 0.0.0.0; else put BIND 127.0.0.1; fi
}

# 200 if the token may use the model
check_token() {
	printf 'header = "Authorization: Bearer %s"\n' "$1" | curl -sL -o /dev/null -m 20 -w '%{http_code}' -K - \
		https://huggingface.co/pyannote/speaker-diarization-community-1/resolve/main/config.yaml || true
}

choose_speakers() {
	local token
	token=${HF_TOKEN:-$(get HF_TOKEN)}
	if [ -z "$token" ] && [ "$ASK" ]; then
		bold "Telling speakers apart"
		say "The model for this is free, but its makers want to know who uses it:"
		say "  1. Log in to https://huggingface.co and accept the terms on"
		say "     https://huggingface.co/pyannote/speaker-diarization-community-1"
		say "  2. Create a token of the type \"Read\" on https://huggingface.co/settings/tokens"
		printf 'Paste the token here (it stays invisible), or press Enter to do without: ' > /dev/tty
		IFS= read -rs token < /dev/tty || true
		echo > /dev/tty
	fi
	token=$(printf '%s' "$token" | tr -d '[:space:]')
	if [ -n "$token" ]; then
		case $(check_token "$token") in
			200) say "The token works." ;;
			401) fail "Hugging Face does not know this token. Copy it again and start this again." ;;
			403) fail "The terms of the model were not accepted with this account yet. Do that and start this again." ;;
			*) say "The token could not be checked. Continuing with it." ;;
		esac
	else
		say "Without a token, recordings are transcribed without speakers. Start this again to add one."
	fi
	put HF_TOKEN "$token"
}

choose_meetings() {
	local meetings default
	default=$(get MEETINGS)
	if [ -n "${MEETINGS:-}" ]; then
		meetings=$MEETINGS
	else
		[ -z "$ASK" ] || bold "Online meetings"
		if yes "Should Quiet Guest be able to join Teams, Zoom, Google Meet and Webex meetings? This needs 5 GB more." "${default:-yes}"; then meetings=yes; else meetings=no; fi
	fi
	put MEETINGS "$meetings"
	[ "$meetings" = yes ] || return 0
	once CREDENTIALS_ENCRYPTION_KEY "$(openssl rand -base64 32 | tr '+/' '-_')"
	once DJANGO_SECRET_KEY "$(random 32)"
	once POSTGRES_PASSWORD "$(random 16)"
	once AWS_ACCESS_KEY_ID "$(random 10)"
	once AWS_SECRET_ACCESS_KEY "$(random 20)"
	once CALENDAR_KEY "$(openssl rand -base64 32)"
	put OUTLOOK_CLIENT_ID "${OUTLOOK_CLIENT_ID:-$(get OUTLOOK_CLIENT_ID)}"
	put OUTLOOK_TENANT_ID "${OUTLOOK_TENANT_ID:-$(get OUTLOOK_TENANT_ID)}"
	# The image for ARM, like in a Mac, is on a branch of its own.
	case $(docker info --format '{{.Architecture}}') in
		aarch64 | arm64) put ATTENDEE_DOCKERFILE Dockerfile.multiarch; put ATTENDEE_SOURCE "${ATTENDEE_SOURCE:-https://github.com/tomorrowflow/attendee.git#arm64}" ;;
		*) put ATTENDEE_DOCKERFILE Dockerfile; put ATTENDEE_SOURCE "${ATTENDEE_SOURCE:-https://github.com/tomorrowflow/attendee.git}" ;;
	esac
}

choose_summaries() {
	local summaries default memory large model
	default=$(get SUMMARIES)
	summaries=${SUMMARIES:-}
	if [ "$(get NVIDIA)" = yes ]; then
		memory=$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits | sort -n | tail -1)
		large=23000
	elif [ "$(uname)" = Darwin ]; then
		memory=$(($(sysctl -n hw.memsize) / 1048576))
		large=40000
		if [ "$summaries" != no ] && ! curl -fsS -m 5 http://localhost:11434/api/tags > /dev/null 2>&1; then
			say ""
			say "Summaries need Ollama. Install it from https://ollama.com/download, open it and start this again."
			summaries=no
		fi
	else
		# Too slow on a processor.
		[ -n "${OLLAMA_ENDPOINT:-}" ] || summaries=no
		memory=0
		large=1
	fi
	if [ -z "$summaries" ]; then
		[ -z "$ASK" ] || bold "Summaries and tasks"
		if yes "Should a language model on this computer write summaries and lists of tasks?" "${default:-yes}"; then summaries=yes; else summaries=no; fi
	fi
	put SUMMARIES "$summaries"
	if [ "$summaries" != yes ]; then
		put OLLAMA_ENDPOINT ""
		return 0
	fi
	model=${SUMMARY_MODEL:-$(get SUMMARY_MODEL)}
	if [ -z "$model" ]; then
		if [ "$memory" -ge $large ]; then model=qwen3.8:27b; else model=gemma4:12b; fi
		[ ! "$ASK" ] || model=$(ask "Which model of Ollama? The suggestion fits the memory of this computer." $model)
	fi
	put SUMMARY_MODEL "$model"
	# Small models find more tasks in shorter sections.
	case $model in *:12b | *:8b) put SUMMARY_TASK_SECTION 12000 ;; *) put SUMMARY_TASK_SECTION "" ;; esac
	put OLLAMA_ENDPOINT "${OLLAMA_ENDPOINT:-$(get OLLAMA_ENDPOINT)}"
	[ -z "$(get OLLAMA_ENDPOINT)" ] || return 0
	if [ "$(get NVIDIA)" = yes ]; then put OLLAMA_ENDPOINT ollama:11434; else put OLLAMA_ENDPOINT host.docker.internal:11434; fi
}

# ---------------------------------------------------------------- Starting

pull_model() {
	[ "$(get SUMMARIES)" = yes ] || return 0
	local model
	model=$(get SUMMARY_MODEL)
	bold "Getting the language model $model"
	case $(get OLLAMA_ENDPOINT) in
		ollama:*) compose exec -T ollama ollama pull "$model" ;;
		host.docker.internal:*)
			if answers "\"name\":\"$model\"" http://localhost:11434/api/tags; then
				say "It is already there."
			else
				answers success http://localhost:11434/api/pull -d "{\"model\":\"$model\",\"stream\":false}"
			fi ;;
		*) say "Get it on the computer with Ollama: ollama pull $model" ;;
	esac || say "The model could not be loaded. Everything else works; start this again to retry."
}

start_attendee() {
	[ "$(get MEETINGS)" = yes ] || return 0
	bold "Preparing online meetings"
	compose --progress quiet up -d attendee-postgres attendee-redis attendee-storage attendee
	local i=0 key
	until compose exec -T attendee python manage.py migrate --check > /dev/null 2>&1; do
		i=$((i + 1))
		[ $i -lt 90 ] || fail "The part for online meetings did not start, see: $HOME_DIR/quiet-guest logs attendee"
		sleep 2
	done
	compose exec -T attendee python - <<-'EOF'
		import os, time, boto3
		s3 = boto3.client("s3", endpoint_url=os.environ["AWS_ENDPOINT_URL"])
		bucket = os.environ["AWS_RECORDING_STORAGE_BUCKET_NAME"]
		for attempt in range(30):
		    try:
		        if bucket not in [b["Name"] for b in s3.list_buckets()["Buckets"]]:
		            s3.create_bucket(Bucket=bucket)
		        break
		    except Exception:
		        if attempt == 29:
		            raise
		        time.sleep(2)
	EOF
	[ -z "$(get ATTENDEE_API_KEY)" ] || return 0
	key=$(compose exec -T attendee python manage.py shell -c '
from accounts.models import Organization
from bots.models import ApiKey, Project
organization, _ = Organization.objects.get_or_create(name="Quiet Guest")
project, _ = Project.objects.get_or_create(name="Quiet Guest", organization=organization)
print("KEY:" + ApiKey.create(project=project, name="quiet-guest")[1])' < /dev/null | sed -n 's/^KEY://p' | tr -d '\r')
	[ -n "$key" ] || fail "The part for online meetings gave no key, see: $HOME_DIR/quiet-guest logs attendee"
	put ATTENDEE_API_KEY "$key"
}

wait_until_ready() {
	local i=0
	say "Waiting for the first start. The models are being downloaded."
	until answers '"status":"ok"' -m 5 "http://localhost:$(get PORT)/api/status"; do
		i=$((i + 1))
		[ $i -lt 300 ] || fail "Quiet Guest did not start. See what the parts say: $HOME_DIR/quiet-guest logs"
		sleep 3
	done
}

install() {
	mkdir -p "$HOME_DIR"
	check_docker
	check_recording
	choose_address
	choose_speakers
	choose_meetings
	choose_summaries
	once DB_PASS "$(random 16)"
	local cores
	cores=$(docker info --format '{{.NCPU}}')
	put CPU_THREADS $((cores > 8 ? 8 : cores))
	if [ "$(get NVIDIA)" = yes ]; then once DEFAULT_MODEL large-v3; else once DEFAULT_MODEL parakeet-tdt-0.6b-v3; fi
	put LT_LOAD_ONLY "${LT_LOAD_ONLY:-$(get LT_LOAD_ONLY)}"
	[ -n "$(get LT_LOAD_ONLY)" ] || put LT_LOAD_ONLY de,en,fr

	bold "Building Quiet Guest"
	say "The first time, this takes a while, depending on the internet connection."
	compose --progress quiet build web app backend api translate
	[ "$(get MEETINGS)" != yes ] || compose --progress quiet build attendee

	start_attendee
	bold "Starting Quiet Guest"
	compose --progress quiet up -d --remove-orphans
	# A shortcut for the commands above.
	printf '#!/bin/sh\nQUIET_GUEST_HOME="%s" exec "%s/install.sh" "$@"\n' "$HOME_DIR" "$HERE" > "$HOME_DIR/quiet-guest"
	chmod +x "$HOME_DIR/quiet-guest"
	pull_model
	wait_until_ready

	bold "Quiet Guest is ready"
	say "On this computer:    http://localhost:$(get PORT)"
	if [ "$(get BIND)" = 0.0.0.0 ]; then
		say "On other computers:  http://$(hostname):$(get PORT)"
		say "                     Enter the same address in the Mac app."
		say "The connection is not encrypted. Do not make it reachable from the internet."
	fi
	say "Status, logs, stop:  $HOME_DIR/quiet-guest status"
	say "Settings and keys:   $ENV_FILE (keep a copy, the data cannot be read without it)"
}

uninstall() {
	[ -f "$ENV_FILE" ] || fail "Quiet Guest is not installed in $HOME_DIR."
	check_recording
	if ! yes "Stop Quiet Guest and remove its programs? The recordings are kept." no; then say "Nothing was changed."; return 0; fi
	compose down --rmi local --remove-orphans
	say ""
	say "The recordings, transcripts and voices are still in Docker. Deleting them cannot be undone."
	if [ "$ASK" ] && [ "$(ask 'Type "delete everything" to delete them, too:' '')" = "delete everything" ]; then
		compose down --volumes
		rm -f "$ENV_FILE" "$HOME_DIR/quiet-guest"
		say "Everything was deleted, except for the folder $HOME_DIR."
	else
		say "They were kept. Installing Quiet Guest again brings them back."
	fi
}

main() {
	local command=${1:-install}
	[ $# -eq 0 ] || shift
	find_source
	if [ "$command" = install ] || [ "$command" = update ]; then
		# What was downloaded is replaced by the newest; a folder from git stays as it is.
		# Quiet Guest has moved: even what was just downloaded from here is replaced by the
		# new repository, whose installer then does not download again.
		if [ -z "$HERE" ] || [ "$HERE" = "$HOME_DIR/source/install" ]; then
			download
			QUIET_GUEST_FRESH=1 QUIET_GUEST_HOME=$HOME_DIR exec bash "$HERE/install.sh" install
		fi
		install
		return
	fi
	[ -n "$HERE" ] || HERE=$HOME_DIR/source/install
	[ -f "$ENV_FILE" ] && [ -f "$HERE/docker-compose.yml" ] || fail "Quiet Guest is not installed yet. Start this without \"$command\"."
	case $command in
		status) compose ps ;;
		start) compose up -d ;;
		stop) check_recording; compose stop ;;
		logs) compose logs --tail 200 "$@" ;;
		compose) compose "$@" ;;
		uninstall) uninstall ;;
		*) fail "Unknown command: $command. Known are status, start, stop, logs, update, compose and uninstall." ;;
	esac
}

# In a function, so that a download that breaks off runs nothing.
main "$@"
