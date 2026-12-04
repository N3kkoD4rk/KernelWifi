#!/usr/bin/env python3
"""scanview: live airodump-ng table that paints APs with clients green."""
import csv, os, shutil, signal, subprocess, sys, time

PREFIX = "/data/local/tmp/scanview"
CSVF = PREFIX + "-01.csv"
GREEN = "\033[1;32m"
RESET = "\033[0m"
SUDO = [] if os.geteuid() == 0 else ["sudo"]
AIRODUMP = shutil.which("airodump-ng") or "/data/data/com.termux/files/usr/sbin/airodump-ng"

def _term(sig, frm):
    raise KeyboardInterrupt
signal.signal(signal.SIGTERM, _term)

def read_state():
    aps, clients = {}, {}
    try:
        with open(CSVF, newline="", errors="replace") as f:
            rows = list(csv.reader(f, skipinitialspace=True))
    except OSError:
        return aps, clients
    section = "ap"
    for r in rows:
        if not r:
            continue
        head = r[0].strip()
        if head == "Station MAC":
            section = "st"
            continue
        if head == "BSSID":
            section = "ap"
            continue
        if section == "ap" and len(r) >= 14 and ":" in head:
            try:
                pwr = int(r[8].strip())
            except ValueError:
                pwr = -999
            aps[head.upper()] = {"pwr": pwr, "ch": r[3].strip(),
                                 "enc": r[5].strip(), "auth": r[7].strip(),
                                 "essid": r[13].strip() or "<hidden>"}
        elif section == "st" and len(r) >= 6:
            b = r[5].strip().upper()
            if b and b != "(NOT ASSOCIATED)":
                clients[b] = clients.get(b, 0) + 1
    return aps, clients

def ensure_mon0():
    if not os.path.exists("/sys/class/net/mon0"):
        subprocess.run(SUDO + ["sh", "/data/local/tmp/alfa-mon.sh"])

def main():
    ensure_mon0()
    subprocess.run(SUDO + ["rm", "-f", CSVF])
    proc = subprocess.Popen(SUDO + [AIRODUMP, "-w", PREFIX,
                                    "--output-format", "csv", "mon0"],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    start = time.time()
    try:
        while True:
            if proc.poll() is not None:
                break
            aps, clients = read_state()
            el = int(time.time() - start)
            withc = sum(1 for b in aps if clients.get(b))
            out = ["\033[H\033[J",
                   "scanview  elapsed %ds  %d networks  %d with clients (green)\n\n"
                   % (el, len(aps), withc),
                   "%-17s  %4s  %3s  %-5s %-4s %3s  ESSID\n"
                   % ("BSSID", "PWR", "CH", "ENC", "AUTH", "CLI")]
            def skey(kv):
                pw = kv[1]["pwr"]
                return 9999 if pw == -1 or pw <= -999 else -pw
            for bssid, a in sorted(aps.items(), key=skey):
                n = clients.get(bssid, 0)
                line = "%-17s  %4d  %3s  %-5s %-4s %3d  %s" % (
                    bssid, a["pwr"], a["ch"], a["enc"], a["auth"], n, a["essid"])
                ghost = a["ch"] == "-1" and a["essid"] == "<hidden>" and n == 0
                if n:
                    out.append(GREEN + line + RESET + "\n")
                elif ghost:
                    out.append("\033[2m" + line + RESET + "\n")
                else:
                    out.append(line + "\n")
            out.append("\nCtrl+C to stop\n")
            sys.stdout.write("".join(out))
            sys.stdout.flush()
            time.sleep(1)
    except KeyboardInterrupt:
        pass
    finally:
        proc.kill()
        try:
            proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            proc.kill()
        subprocess.run(SUDO + ["rm", "-f", CSVF])
        print("\nstopped")

if __name__ == "__main__":
    main()
