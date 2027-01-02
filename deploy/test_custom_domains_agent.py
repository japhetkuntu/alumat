"""Run: python3 -m unittest deploy/test_custom_domains_agent.py

The job against the real Nginx template and a fake API, with nginx, systemctl and certbot replaced."""
import importlib.util
import os
import pathlib
import subprocess
import tempfile
import unittest
from unittest import mock

HERE = pathlib.Path(__file__).parent
spec = importlib.util.spec_from_file_location("agent", HERE / "custom-domains-agent.py")
agent = importlib.util.module_from_spec(spec)
spec.loader.exec_module(agent)

MAIN = (HERE / "nginx.ssl.conf").read_text().replace("__PLATFORM_BASE_DOMAIN__", "alumunion.com") \
    .replace("__ADMIN_BASE_DOMAIN__", "admin.alumunion.com").replace("__PLATFORM_SUBDOMAIN__", "platform.alumunion.com")
DOMAIN = "alumni.school.edu"


class AgentTests(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        root = pathlib.Path(self.dir.name)
        (root / "sites").mkdir()
        (root / "main").write_text(MAIN)
        for name, value in dict(MAIN_CONF=str(root / "main"), SITES_DIR=str(root / "sites"), WEBROOT=str(root / "acme"), LOCK=str(root / "lock")).items():
            self.patch(name, value)
        self.commands, self.fail, self.reports = [], set(), []
        self.patch("run", self.run_command)
        self.patch("check_live", lambda domain: None)
        self.patch("log", lambda message: None)

    def patch(self, name, value):
        p = mock.patch.object(agent, name, value)
        p.start()
        self.addCleanup(p.stop)

    def run_command(self, *command, timeout=0):
        self.commands.append(command)
        failed = command[0] in self.fail
        output = "  Detail: 203.0.113.9: Invalid response from http://x/.well-known/acme-challenge/y: 404" if failed else ""
        return subprocess.CompletedProcess(command, 1 if failed else 0, output, "")

    def go(self, **plan):
        plan = {"setup": [], "active": [], "remove": []} | {k: [{"id": d, "domain": d} for d in v] for k, v in plan.items()}

        def call(path, body=None):
            if path == "/plan":
                return plan
            self.reports.append((path.split("/")[1], body["outcome"], body["problem"]))
        with mock.patch.object(agent, "call", call):
            return agent.main()

    def site(self, domain=DOMAIN):
        return agent.read(agent.conf_path(domain))

    def test_the_site_is_the_member_portal_under_the_institutions_name(self):
        self.assertEqual(self.go(setup=[DOMAIN]), 0)
        self.assertEqual(self.reports, [(DOMAIN, "active", None)])
        site = self.site()
        self.assertEqual(site.count(f"server_name {DOMAIN};"), 2)
        self.assertIn(f"/etc/letsencrypt/live/{DOMAIN}/privkey.pem;", site)
        self.assertNotIn("alumunion.com", "\n".join(l for l in site.splitlines() if not l.strip().startswith("#")))
        self.assertIn("proxy_pass http://127.0.0.1:5002;", site)
        self.assertNotIn("127.0.0.1:5001", site)
        self.assertNotIn("127.0.0.1:5003", site)
        self.assertIn('Strict-Transport-Security "max-age=15768000"', site)
        self.assertNotIn("includeSubDomains", site)
        self.assertEqual(len(agent.server_blocks(site)), 2)

    def test_the_certificate_is_asked_for_only_after_the_challenge_is_reachable(self):
        self.go(setup=[DOMAIN])
        self.assertEqual([c[0] for c in self.commands], ["nginx", "systemctl", "certbot", "nginx", "systemctl"])

    def test_a_refused_certificate_is_reported_in_words_and_leaves_nothing_behind(self):
        self.fail = {"certbot"}
        self.assertEqual(self.go(setup=[DOMAIN]), 1)
        self.assertIsNone(self.site())
        (_, outcome, problem), = self.reports
        self.assertEqual(outcome, "failed")
        self.assertIn("Invalid response", problem)

    def test_when_nginx_refuses_the_files_go_back(self):
        self.go(setup=[DOMAIN])
        before = self.site()
        pathlib.Path(agent.MAIN_CONF).write_text(MAIN.replace("limit_conn conn_per_ip 100;", "limit_conn conn_per_ip 50;"))
        self.fail = {"nginx"}
        self.assertEqual(self.go(active=[DOMAIN]), 1)
        self.assertEqual(self.site(), before)

    def test_a_change_to_the_main_config_reaches_working_domains_and_no_change_means_no_reload(self):
        self.go(setup=[DOMAIN])
        self.commands.clear()
        self.go(active=[DOMAIN])
        self.assertEqual(self.commands, [])
        pathlib.Path(agent.MAIN_CONF).write_text(MAIN.replace("limit_conn conn_per_ip 100;", "limit_conn conn_per_ip 50;"))
        self.go(active=[DOMAIN])
        self.assertIn("limit_conn conn_per_ip 50;", self.site())

    def test_removing_takes_the_site_down(self):
        self.go(setup=[DOMAIN])
        self.reports.clear()
        self.go(remove=[DOMAIN])
        self.assertIsNone(self.site())
        self.assertEqual(self.reports, [(DOMAIN, "removed", None)])

    def test_a_domain_removed_altogether_while_it_was_set_up_leaves_nothing_behind(self):
        def call(path, body=None):
            if path == "/plan":
                return {"setup": [{"id": "1", "domain": DOMAIN}], "active": [], "remove": []}
            raise agent.urllib.error.HTTPError(path, 404, "Not Found", {}, None)
        with mock.patch.object(agent, "call", call):
            agent.main()
        self.assertIsNone(self.site())

    def test_watching_carries_on_after_a_bad_round(self):
        rounds = []

        def work():
            rounds.append(1)
            if len(rounds) == 1:
                raise ValueError("bad answer")

        def pause(seconds):
            if len(rounds) == 3:
                raise KeyboardInterrupt
        self.patch("work", work)
        with mock.patch.object(agent.sys, "argv", ["job", "--watch"]), mock.patch.object(agent.time, "sleep", pause):
            self.assertRaises(KeyboardInterrupt, agent.main)
        self.assertEqual(len(rounds), 3)

    def test_one_bad_domain_does_not_stop_the_next(self):
        original = agent.get_certificate
        self.patch("get_certificate", lambda d: (_ for _ in ()).throw(agent.SetupError("no")) if d == "a.school.edu" else original(d))
        self.go(setup=["a.school.edu", DOMAIN])
        self.assertEqual([r[1] for r in self.reports], ["failed", "active"])

    def test_host_names_that_could_escape_are_refused(self):
        for bad in ("../../etc/passwd.a", "a.edu; rm -rf /", "-a.edu", "a.edu\n", "$host.edu", "nodots"):
            with self.assertRaises(SystemExit):
                self.go(setup=[bad])
        self.assertEqual(os.listdir(agent.SITES_DIR), [])


if __name__ == "__main__":
    unittest.main()
