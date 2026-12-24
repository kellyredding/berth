require "../spec_helper"

private INSTALL_APP = File.expand_path("../../../../install.app.sh", __DIR__)

# Runs install.app.sh's rk_before_record as install-core.sh does, under set -e
# with its rk_step, in a HOME of the sandbox's own whose PATH finds the
# stand-in lsregister first.
private def before_record(sandbox : SpecHelper::Sandbox, register : Bool = true) : SpecHelper::Result
  script = %(set -euo pipefail; rk_step() { printf '  %s\\n' "$*"; }; . "$1"; RK_REGISTER="$2"; rk_before_record)
  stdout = IO::Memory.new
  stderr = IO::Memory.new
  status = Process.run("/bin/bash", ["-c", script, "bash", INSTALL_APP, register.to_s], output: stdout, error: stderr,
    env: {"HOME" => sandbox.root.to_s, "PATH" => "#{sandbox.fakes}:/usr/bin:/bin"} of String => String?)
  SpecHelper::Result.new(stdout.to_s, stderr.to_s, status.exit_code? || 1)
end

describe "install.sh's step before the record" do
  it "never registers the template, and undoes a registration of it or of anything beside it" do
    SpecHelper.sandbox do |sandbox|
      template = "#{sandbox.root}/.berth/template/Berth.app"
      sandbox.register([
        {template, "com.kellyredding.berth"},
        {"#{template}.new", "com.kellyredding.berth"},
        {"#{sandbox.root}/Applications/Docs.app", "com.kellyredding.berth.docs"},
        {"/src/berth/BerthApp/build/Build/Products/Release/Berth.app", "com.kellyredding.berth"},
      ])
      result = before_record(sandbox)
      result.exit_code.should eq(0), result.stderr
      result.stdout.should eq("  Unregistered #{template} from Launch Services\n" \
                              "  Unregistered #{template}.new from Launch Services\n")
      sandbox.calls("lsregister").should eq(["-dump", "-u #{template}", "-u #{template}.new"])
    end
  end

  it "leaves Launch Services alone under --no-register" do
    SpecHelper.sandbox do |sandbox|
      sandbox.register([{"#{sandbox.root}/.berth/template/Berth.app", "com.kellyredding.berth"}])
      result = before_record(sandbox, register: false)
      result.exit_code.should eq(0), result.stderr
      result.stdout.should be_empty
      sandbox.calls("lsregister").should be_empty
    end
  end

  it "says when the registrations can't be read, or one won't go, and never fails the install for it" do
    SpecHelper.sandbox do |sandbox|
      template = "#{sandbox.root}/.berth/template/Berth.app"
      SpecHelper.write_executable(sandbox.fakes / "lsregister", <<-SH)
        #!/bin/sh
        [ "$1" = -dump ] && printf 'path:                       %s (0x1)\\n' "#{template}" && exit 0
        exit 1
        SH
      stuck = before_record(sandbox)
      stuck.exit_code.should eq(0), stuck.stderr
      stuck.stdout.should eq("  Could not unregister #{template} from Launch Services; run lsregister -u on it\n")

      SpecHelper.write_executable(sandbox.fakes / "lsregister", "#!/bin/sh\nexit 1\n")
      unread = before_record(sandbox)
      unread.exit_code.should eq(0), unread.stderr
      unread.stdout.should eq("  Could not read Launch Services' registrations; run berth doctor to check the " \
                              "template is not registered\n")
    end
  end
end
