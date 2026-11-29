"""抓登录请求：记录全部 host，lizi 详细记录"""
import time

LOG = "login-capture.log"
ALL = "all-hosts.log"

def _log(f, line):
    with open(f, "a", encoding="utf-8") as fh:
        fh.write(time.strftime("[%H:%M:%S] ") + line + "\n")

def response(flow):
    try:
        req = flow.request
        host = req.host
        _log(ALL, req.method + " " + host + req.path[:80])
        if "lizi" not in host:
            return
        body = req.get_text() or ""
        _log(LOG, "=== " + req.method + " " + req.scheme + "://" + host + req.path)
        _log(LOG, "REQ-HDRS: " + str(dict(req.headers)))
        if body:
            _log(LOG, "REQ-BODY: " + body[:3000])
        if flow.response:
            resp = flow.response.get_text() or ""
            _log(LOG, "RESP[" + str(flow.response.status_code) + "]: " + resp[:3000])
        _log(LOG, "---")
    except Exception as e:
        _log(ALL, "ERR " + str(e))
