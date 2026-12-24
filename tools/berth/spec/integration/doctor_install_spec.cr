require "../spec_helper"

# Berth's own checks, without ReleaseKit's before them: each line's level, name
# and detail.
private def named(result : SpecHelper::Result, name : String) : Array(Tuple(String, String))
  result.stdout.lines.compact_map do |line|
    match = line.match(/\A(\S+) +#{Regex.escape(name)}: (.*)\z/)
    match ? {match[1], match[2]} : nil
  end
end

private def own_checks(sandbox : SpecHelper::Sandbox) : SpecHelper::Result
  SpecHelper.run(sandbox, [Berth::Commands::Doctor::OWN_CHECKS, "0"])
end

describe "berth doctor in an install" do
  it "runs ReleaseKit's check on the template's folder, then its own, exiting non-zero when either is off" do
    SpecHelper.sandbox do |sandbox|
      SpecHelper.write_install(sandbox)
      cli = SpecHelper.install_cli(sandbox, %(echo "helper $*"\nexit "$FAKE_DOCTOR_EXIT"))
      ok = SpecHelper.run(sandbox, ["doctor"], {"FAKE_DOCTOR_EXIT" => "0"} of String => String?, binary: cli.to_s)
      ok.exit_code.should eq(0), ok.stdout
      ok.stdout.should start_with("helper --doctor --apps-dir #{sandbox.root}/template\n\nok   config path: ")
      named(ok, "sign script").should eq([{"ok", "#{sandbox.root}/libexec/bin/lib/sign-app.sh"}])

      off = SpecHelper.run(sandbox, ["doctor"], {"FAKE_DOCTOR_EXIT" => "1"} of String => String?, binary: cli.to_s)
      off.exit_code.should eq(1)
      off.stdout.should contain("ok   config path: ")

      File.delete((sandbox.root / "libexec" / "bin" / "lib" / "sign-app.sh").to_s)
      own = SpecHelper.run(sandbox, ["doctor"], {"FAKE_DOCTOR_EXIT" => "0"} of String => String?, binary: cli.to_s)
      own.exit_code.should eq(1)
      named(own, "sign script").should eq(
        [{"off", "#{sandbox.root}/libexec/bin/lib/sign-app.sh is missing; `berth sites build --sign op` needs it, " \
                 "and `berth update` installs it again"}])
    end
  end

  it "prints both parts as one JSON object with --json, exiting as the plain doctor does" do
    SpecHelper.sandbox do |sandbox|
      SpecHelper.write_install(sandbox)
      cli = SpecHelper.install_cli(sandbox, %(echo "ok   helper $*"\necho "All 1 checks are ok.")).to_s
      sign_script = sandbox.root / "libexec" / "bin" / "lib" / "sign-app.sh"
      [{true, "ok", "sign script: #{sign_script}"},
       {false, "off", "sign script: #{sign_script} is missing; `berth sites build --sign op` needs it, " \
                      "and `berth update` installs it again"}].each do |ok, level, detail|
        File.delete(sign_script.to_s) unless ok
        plain = SpecHelper.run(sandbox, ["doctor"], binary: cli)
        result = SpecHelper.run(sandbox, ["doctor", "--json"], binary: cli)
        plain.exit_code.should eq(ok ? 0 : 1), plain.stdout
        result.exit_code.should eq(plain.exit_code), result.stderr

        json = JSON.parse(result.stdout)
        json["app"].should eq("Berth")
        json["ok"].should eq(ok)
        checks = json["checks"].as_a
        checks.first.should eq({"part" => "install", "level" => "ok",
                                "detail" => "helper --doctor --apps-dir #{sandbox.root}/template"})
        checks.should contain({"part" => "app", "level" => level, "detail" => detail})
        printed = plain.stdout.lines.reject { |line| line.empty? || line.starts_with?("All ") }
        checks.map { |check| "#{check["level"].as_s.ljust(5)}#{check["detail"]}" }.should eq(printed)
      end
    end
  end

  it "warns when Launch Services knows the template, which must never open or be offered links" do
    SpecHelper.sandbox do |sandbox|
      SpecHelper.write_install(sandbox)
      sandbox.register([{"/Applications/Other.app", "com.example.other"}])
      named(own_checks(sandbox), "template registered").should eq(
        [{"ok", "no: Launch Services does not know the template"}])

      staged = "#{sandbox.root}/template/Berth.app.new"
      sandbox.register([{sandbox.template.to_s, "com.kellyredding.berth"}, {staged, "com.kellyredding.berth"}])
      result = own_checks(sandbox)
      result.exit_code.should eq(0)
      named(result, "template registered").should eq([sandbox.template.to_s, staged].map do |path|
        {"warn", "Launch Services knows the template at #{path}, which must never open or be offered links; " \
                 "`lsregister -u #{path}` unregisters it, as the next install does"}
      end)
      sandbox.calls("lsregister").should eq(["-dump", "-dump"])
    end
  end

  it "prints ~ for HOME, as given or with its links resolved, only where it is a whole path" do
    SpecHelper.sandbox do |sandbox|
      SpecHelper.write_install(sandbox)
      home = sandbox.root.to_s
      link = "#{home}/home-link"
      File.symlink(home, link)
      Dir.mkdir_p("#{home}/dotfiles")
      File.write("#{home}/dotfiles/config.json", %({"sites": {"docs": {"name": "Docs", "url": "https://docs.example.com/"}}}))
      File.symlink("#{home}/dotfiles/config.json", sandbox.config.to_s)
      docs = SpecHelper.write_site_app(sandbox.applications / "Docs.app", "docs")
      copies = [docs.to_s, "#{link}/Old/Docs.app", "#{home}2/Docs.app", "/Volumes/b#{home}/Docs.app"]
      sandbox.register([{sandbox.template.to_s, "com.kellyredding.berth"}] +
                       copies.map { |path| {path, "com.kellyredding.berth.docs"} })
      result = SpecHelper.run(sandbox, [Berth::Commands::Doctor::OWN_CHECKS, "0"], {"HOME" => link} of String => String?)
      result.exit_code.should eq(0), result.stdout

      named(result, "config path").should eq([{"ok", "~/config.json -> ~/dotfiles/config.json"}])
      named(result, "template registered").should eq(
        [{"warn", "Launch Services knows the template at ~/template/Berth.app, which must never open or be " \
                  "offered links; `lsregister -u ~/template/Berth.app` unregisters it, as the next install does"}])
      named(result, "sign script").should eq([{"ok", "~/libexec/bin/lib/sign-app.sh"}])
      named(result, "docs app").should eq([{"ok", "~/Applications/Docs.app: com.kellyredding.berth.docs, version 0.1.0"}])
      others = ["~/Old/Docs.app", "#{home}2/Docs.app", "/Volumes/b#{home}/Docs.app"].map do |path|
        {"warn", "another copy of com.kellyredding.berth.docs is registered at #{path}"}
      end
      named(result, "docs registered").should eq([{"ok", "Launch Services knows ~/Applications/Docs.app"}] + others)
      # Only the two copies outside HOME keep its path.
      result.stdout.lines.count(&.includes?(home)).should eq(2)
    end
  end

  it "says which site apps were built from the installed template, and to rebuild the others" do
    SpecHelper.sandbox do |sandbox|
      SpecHelper.write_install(sandbox)
      SpecHelper.write_site_app(sandbox.applications / "Docs.app", "docs", commit: "abc123def456")
      SpecHelper.write_site_app(sandbox.applications / "Mail.app", "mail", commit: "0ld0ld0ld0ld")
      result = own_checks(sandbox)
      result.exit_code.should eq(0), result.stdout

      named(result, "docs build").should eq([{"ok", "from the installed template (abc123def456)"}])
      named(result, "mail build").should eq([{"warn", "built from the template at 0ld0ld0ld0ld, not the installed one " \
                                                      "(abc123def456); rebuild with `berth sites build --all`"}])

      SpecHelper.write_site_app(sandbox.applications / "Mail.app", "mail")
      named(own_checks(sandbox), "mail build").should eq(
        [{"warn", "built from a template with no build commit, not the installed one (abc123def456); " \
                  "rebuild with `berth sites build --all`"}])
    end
  end

  it "does not compare site apps with a template when there is no install record" do
    SpecHelper.sandbox do |sandbox|
      SpecHelper.write_site_app(sandbox.applications / "Docs.app", "docs", commit: "0ld0ld0ld0ld")
      named(own_checks(sandbox), "docs build").should be_empty
      named(own_checks(sandbox), "template registered").should be_empty
    end
  end
end
