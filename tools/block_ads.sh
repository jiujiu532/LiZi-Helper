#!/system/bin/sh
# 栗子漫画广告域名拉黑（TLS SNI 明文匹配，不影响业务域 mh.lizimh.net）
# 幂等：先删旧规则再加
CH=OUTPUT

del() {
  iptables -D $CH -p tcp --dport 443 -m string --string "$1" --algo bm -j REJECT 2>/dev/null
  iptables -D $CH -p tcp --dport 80  -m string --string "$1" --algo bm -j REJECT 2>/dev/null
}
add() {
  iptables -C $CH -p tcp --dport 443 -m string --string "$1" --algo bm -j REJECT 2>/dev/null || \
    iptables -I $CH 1 -p tcp --dport 443 -m string --string "$1" --algo bm -j REJECT
  iptables -C $CH -p tcp --dport 80  -m string --string "$1" --algo bm -j REJECT 2>/dev/null || \
    iptables -I $CH 1 -p tcp --dport 80  -m string --string "$1" --algo bm -j REJECT
}

# 清旧
for d in kuaishou gifshow kskwai gskwai ksapisrv gdt.qq.com anythink taku sigmob beizi talkingdata adnet.lizimh.com admod.lizi.la; do del "$d"; done

# 快手系
add kuaishou.com
add gifshow.com
add kskwai.com
add gskwai.com
add ksapisrv.com
# 腾讯优量汇
add gdt.qq.com
# AnyThink/TAKU
add anythink
add taku
# Sigmob / BeiZi
add sigmob
add beizi
# TalkingData 统计（App 内 TD_ 前缀确认存在）
add talkingdata
# App 自家广告域（DNS 本来就失败，双保险）
add adnet.lizimh.com
add admod.lizi.la

echo DONE
iptables -S $CH | grep -c REJECT
