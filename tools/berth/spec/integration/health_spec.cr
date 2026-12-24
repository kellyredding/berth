require "../spec_helper"

# Berth's own checks as text, without ReleaseKit's before them.
private def own_checks : Array(String)
  [Berth::Commands::Doctor::OWN_CHECKS, "0"]
end

describe "berth doctor" do
  it "without ReleaseKit's helper, says so, checks the config and each site's app, and fails" do
    SpecHelper.sandbox do |sandbox|
      result = SpecHelper.run(sandbox, ["doctor"])
      result.exit_code.should eq(1)
      result.stderr.should contain("so this copy of Berth can't check its install")
      result.stdout.should eq(<<-TEXT)

        ok    config path  #{sandbox.config} (missing: using the built-in starter)
        ok    config       valid: 2 sites (docs, mail)
        warn  docs app     not built: no #{sandbox.applications}/Docs.app; run `berth sites build docs`
        warn  mail app     not built: no #{sandbox.applications}/Mail.app; run `berth sites build mail`

        TEXT
    end
  end

  it "checks each built site app: its stamp, signer, registration and whether it runs" do
    SpecHelper.sandbox do |sandbox|
      docs = SpecHelper.write_site_app(sandbox.applications / "Docs.app", "docs")
      mail = SpecHelper.write_site_app(sandbox.applications / "Mail.app", "mail", signer: "adhoc")
      sandbox.register([
        {docs.to_s, "com.kellyredding.berth.docs"},
        {"/Users/me/Old/Docs.app", "com.kellyredding.berth.docs"},
      ])
      status = %({"ok": true, "data": {"version": "0.1.0", "pid": 4242, "site": "docs"}})
      SpecHelper.with_app(sandbox, "docs", {"status" => status}) do
        result = SpecHelper.run_live(sandbox, own_checks)
        result.exit_code.should eq(0), result.stderr
        lines = result.stdout.lines
        lines.should contain("ok    docs app         #{docs}: com.kellyredding.berth.docs, version 0.1.0")
        lines.should contain("ok    docs signer      Berth Release Signing")
        lines.should contain("ok    docs registered  Launch Services knows #{docs}")
        lines.should contain("warn  docs registered  another copy of com.kellyredding.berth.docs is registered at /Users/me/Old/Docs.app")
        lines.should contain("ok    docs running     running (pid 4242, version 0.1.0)")
        lines.should contain("warn  mail signer      signed ad hoc: macOS may forget its notification permission " \
                             "and login item; rebuild with `berth sites build mail`")
        lines.should contain("warn  mail registered  Launch Services does not know #{mail}; `berth sites build mail` registers it")
        lines.should contain("info  mail running     not running")
      end
    end
  end

  it "fails when a site's app is another site's or its signature does not verify" do
    SpecHelper.sandbox do |sandbox|
      SpecHelper.write_site_app(sandbox.applications / "Docs.app", "mail", "com.kellyredding.berth.mail")
      SpecHelper.write_site_app(sandbox.applications / "Mail.app", "mail", signer: nil)
      result = SpecHelper.run(sandbox, own_checks)
      result.exit_code.should eq(1)
      result.stdout.should contain("FAIL  docs app         #{sandbox.applications}/Docs.app is not docs's app: its bundle " \
                                   "identifier is com.kellyredding.berth.mail and BerthSite mail, not " \
                                   "com.kellyredding.berth.docs and docs")
      result.stdout.should contain("FAIL  mail signer      its signature does not verify: " \
                                   "#{sandbox.applications}/Mail.app: code object is not signed at all")
    end
  end

  it "says when a site's app is a link, and a copy registered while it is not built" do
    SpecHelper.sandbox do |sandbox|
      target = SpecHelper.write_site_app(sandbox.root / "build" / "Docs.app", "docs")
      Dir.mkdir_p(sandbox.applications.to_s)
      File.symlink(target.to_s, (sandbox.applications / "Docs.app").to_s)
      sandbox.register([{target.to_s, "com.kellyredding.berth.docs"},
                        {"/Users/me/Old/Mail.app", "com.kellyredding.berth.mail"}])
      result = SpecHelper.run(sandbox, own_checks)
      result.exit_code.should eq(0), result.stderr
      result.stdout.should contain("warn  docs app         #{sandbox.applications}/Docs.app: com.kellyredding.berth.docs, " \
                                   "version 0.1.0, through a link to #{target}; `berth sites build docs` replaces " \
                                   "the link with a signed copy")
      result.stdout.should contain("ok    docs registered  Launch Services knows #{sandbox.applications}/Docs.app")
      result.stdout.should contain("warn  mail registered  another copy of com.kellyredding.berth.mail is registered " \
                                   "at /Users/me/Old/Mail.app")
    end
  end

  it "fails on an invalid config and warns about warnings" do
    SpecHelper.sandbox do |sandbox|
      sandbox.write_config(%({"sites": {"mail": {"name": "Mail", "url": "https://mail.example.com/", ) +
                           %("mailto": "https://mail.example.com/?to=%s"}}}))
      warned = SpecHelper.run(sandbox, own_checks)
      warned.exit_code.should eq(0)
      warned.stdout.should contain("warn  config       sites.mail.mailto: unused")

      sandbox.write_config(%({"sites": {"mail": {"name": "Mail"}}}))
      failed = SpecHelper.run(sandbox, own_checks)
      failed.exit_code.should eq(1)
      failed.stdout.should contain("FAIL  config       invalid: sites.mail.url: required; an https URL")
    end
  end

  it "refuses --json, naming the commands that take it" do
    SpecHelper.sandbox do |sandbox|
      result = SpecHelper.run(sandbox, ["doctor", "--json"])
      result.exit_code.should eq(2)
      result.stderr.should contain("doctor has no --json output; use `berth status --json` and `berth config validate --json`")
    end
  end

  it "reports a dangling config link as a failed check" do
    SpecHelper.sandbox do |sandbox|
      File.symlink((sandbox.root / "gone.json").to_s, sandbox.config.to_s)
      result = SpecHelper.run(sandbox, own_checks)
      result.exit_code.should eq(1)
      result.stdout.should contain("FAIL  config path  #{sandbox.config} is a symlink to #{sandbox.root}/gone.json, which does not exist")
    end
  end
end
