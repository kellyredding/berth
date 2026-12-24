require "../spec_helper"

# Berth's own checks, without ReleaseKit's before them: each line's level, name
# and detail.
private def named(result : SpecHelper::Result, name : String) : Array(Tuple(String, String))
  result.stdout.lines.compact_map do |line|
    match = line.match(/\A(\S+)\s+#{Regex.escape(name)}\s\s+(.*)\z/)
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
      ok.stdout.should start_with("helper --doctor --apps-dir #{sandbox.root}/template\n\nok    config path")
      named(ok, "sign script").should eq([{"ok", "#{sandbox.root}/libexec/bin/lib/sign-app.sh"}])

      off = SpecHelper.run(sandbox, ["doctor"], {"FAKE_DOCTOR_EXIT" => "1"} of String => String?, binary: cli.to_s)
      off.exit_code.should eq(1)
      off.stdout.should contain("ok    config path")

      File.delete((sandbox.root / "libexec" / "bin" / "lib" / "sign-app.sh").to_s)
      own = SpecHelper.run(sandbox, ["doctor"], {"FAKE_DOCTOR_EXIT" => "0"} of String => String?, binary: cli.to_s)
      own.exit_code.should eq(1)
      named(own, "sign script").should eq(
        [{"FAIL", "#{sandbox.root}/libexec/bin/lib/sign-app.sh is missing; `berth sites build --sign op` needs it, " \
                  "and `berth update` installs it again"}])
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
