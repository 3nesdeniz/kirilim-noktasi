"""Geliştirme için numara kontrol sunucusu. .NET API bu ucu sunana kadar kullanılır.

    python3 tool/numara_sunucusu.py        # 127.0.0.1:8001

Sözleşme (taslak):
    POST /numbers/check {"number_sha256": "<+905XXXXXXXXX metninin SHA-256 özeti>"}
    -> {"flagged": true, "reports": 3}   # reports: şikâyet eden bağımsız aile sayısı
    -> {"flagged": false}

Kendi telefonunuzla denemek için numara dosyaya yazılmadan verilir (izni olan bir numara):

    KALKAN_TEST_NUMBERS="+905XXXXXXXXX" python3 tool/numara_sunucusu.py

Dosyadaki numaralar sentetiktir. İstekler loglanmaz. Neyin işaretli sayılacağına sunucu karar verir;
uygulama eşik bilmez.
"""

import hashlib
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

REPORTS = {"+905000000099": 3}  # sentetik örnek
# Deneme numaraları yalnızca ortam değişkeninden gelir; repoya girmez.
for number in os.environ.get("KALKAN_TEST_NUMBERS", "").split(","):
    if number.strip():
        REPORTS[number.strip()] = 3
BY_HASH = {hashlib.sha256(number.encode()).hexdigest(): count for number, count in REPORTS.items()}


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        if self.path != "/numbers/check":
            self.send_error(404)
            return
        try:
            length = int(self.headers.get("Content-Length", 0))
            digest = json.loads(self.rfile.read(min(length, 1000)))["number_sha256"]
            count = BY_HASH.get(digest)
        except (ValueError, KeyError, TypeError):
            self.send_error(422)
            return
        body = {"flagged": True, "reports": count} if count else {"flagged": False}
        data = json.dumps(body).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", 8001), Handler).serve_forever()
