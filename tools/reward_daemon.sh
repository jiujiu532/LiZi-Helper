#!/system/bin/sh
# 栗子漫画每日奖励自动领取守护（设备侧，root）
# 开机由 lizi-reward APK 触发；也可手动: su -c sh /data/local/tmp/reward_daemon.sh now
LOG=/data/local/tmp/reward.log
API=https://mh.lizimh.net

log() { echo "[$(date '+%m-%d %H:%M:%S')] $*" >> $LOG; }

get_jwt() {
  grep -o 'flutter.auth[^<]*' /data/data/com.hbsclj.uth/shared_prefs/FlutterSharedPreferences.xml \
    | grep -o 'eyJ[A-Za-z0-9._-]*'
}

uid_of() {
  p=$(echo "$1" | cut -d. -f2 | tr '_-' '/+')
  case $(( ${#p} % 4 )) in 2) p="${p}==";; 3) p="${p}=";; esac
  echo "$p" | base64 -d 2>/dev/null | grep -o '[0-9][0-9]*'
}

api() { # $1=path $2=query  -> stdout
  curl -s -m 15 -H "authorization: $JWT" -A "Dart/3.5 (dart:io)" "$API$1?$2"
}

jnum() { echo "$1" | grep -o "\"$2\"[: ]*[-0-9]*" | grep -o '[-0-9]*$'; }

run_once() {
  JWT=$(get_jwt)
  [ -n "$JWT" ] || { log "ERR no jwt"; return 1; }
  UID=$(uid_of "$JWT")
  [ -n "$UID" ] || { log "ERR no uid"; return 1; }
  TODAY=$(date '+%Y-%m-%d')
  P=$(api /app/api/ad/reward/progress "t=$(date +%s)")
  CC=$(jnum "$P" completed_count); DL=$(jnum "$P" daily_limit); RD=$(jnum "$P" reward_date)
  log "uid=$UID progress=$CC/$DL reward_date=$RD"
  [ "$RD" = "$TODAY" ] || { log "WARN reward_date=$RD != today, skip"; return 0; }
  [ "$CC" -ge "$DL" ] 2>/dev/null && { log "OK already full"; return 0; }

  N=0
  while [ "$N" -lt 12 ]; do
    N=$((N+1))
    TX=$(cat /proc/sys/kernel/random/uuid | tr -d '-')
    MS=$(( $(date +%s) * 1000 ))
    R=$(api /app/api/ad/reward/query "transId=${TX}_${UID}_${MS}&t=$(date +%s)")
    CODE=$(jnum "$R" code)
    sleep 3
    P=$(api /app/api/ad/reward/progress "t=$(date +%s)")
    CC=$(jnum "$P" completed_count); DL=$(jnum "$P" daily_limit)
    log "query#$N code=$CODE -> $CC/$DL"
    [ "$CC" -ge "$DL" ] 2>/dev/null && { log "OK full $CC/$DL"; return 0; }
    [ "$CODE" = "200" ] || { log "WARN code=$CODE, backoff"; sleep 30; }
    CU=$(jnum "$P" cooldown_until); NOW=$(date +%s)
    [ "$CU" -gt "$NOW" ] 2>/dev/null && sleep $(( CU - NOW + 2 ))
  done
  log "WARN give up after $N tries"
}

# 主循环：启动立即跑一次，然后每天 09:05 再跑
log "===== daemon start ($1) ====="
while true; do
  run_once
  # 睡到明早 09:05
  NOW=$(date +%s); TOMORROW=$(date -d "tomorrow 09:05" +%s 2>/dev/null)
  [ -n "$TOMORROW" ] || TOMORROW=$(( NOW + 86400 ))
  W=$(( TOMORROW - NOW )); [ "$W" -lt 60 ] && W=3600
  log "sleep ${W}s until next run"
  sleep $W
done
