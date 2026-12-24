require "../spec_helper"

private REPO = File.expand_path("../../../..", __DIR__)

# Runs a sign-app.sh with a HOME of its own, whose keychain search list names
# a keychain that exists, and no `op` on PATH nor any key source, so a signing
# that gets as far as asking for the identity stops there.
private def sign(sandbox : SpecHelper::Sandbox, script : String, args : Array(String),
                 env : Hash(String, String?) = {} of String => String?) : SpecHelper::Result
  home = sandbox.root / "home"
  Dir.mkdir_p((home / "Library" / "Preferences").to_s)
  Dir.mkdir_p((home / "Library" / "Keychains").to_s)
  File.touch((home / "Library" / "Keychains" / "login.keychain-db").to_s)
  stdout = IO::Memory.new
  stderr = IO::Memory.new
  status = Process.run(script, args, output: stdout, error: stderr, env: sandbox.env.merge({
    "HOME" => home.to_s, "PATH" => "/usr/bin:/bin",
  } of String => String?).merge(env))
  SpecHelper::Result.new(stdout.to_s, stderr.to_s, status.exit_code? || 1)
end

# The archive's libexec folder, as bin/package stages it (RK_STAGED_PATHS) and
# an install holds it.
private def installed_script(sandbox : SpecHelper::Sandbox) : String
  staged = IO::Memory.new
  Process.run("/bin/bash", ["-c", %(. "$1/bin/lib/app.sh"; printf '%s\\n' $RK_STAGED_PATHS), "bash", REPO], output: staged)
  staged.to_s.lines.each do |line|
    source, _, target = line.partition('=')
    Process.run("/usr/bin/ditto", [File.join(REPO, source), (sandbox.root / target).to_s]).success?.should be_true
  end
  (sandbox.root / "libexec" / "bin" / "lib" / "sign-app.sh").to_s
end

private def bundle(sandbox : SpecHelper::Sandbox) : Path
  app = SpecHelper.write_bundle(sandbox.root / ".berth-new.Docs.app",
    "<key>CFBundleIdentifier</key><string>com.kellyredding.berth.docs</string>")
  File.copy("/usr/bin/true", (app / "Contents" / "MacOS" / "Berth").to_s)
  app
end

describe "sign-app.sh" do
  {"in a checkout" => false, "in an install" => true}.each do |where, installed|
    it "#{where}, signs a site app ad hoc as its own bundle identifier" do
      SpecHelper.sandbox do |sandbox|
        script = installed ? installed_script(sandbox) : File.join(REPO, "bin/lib/sign-app.sh")
        app = bundle(sandbox)
        result = sign(sandbox, script, ["adhoc", app.to_s],
          {"BERTH_SIGNING_OP_ACCOUNT" => nil, "BERTH_SIGNING_OP_ITEM" => nil} of String => String?)
        result.exit_code.should eq(0), result.stderr
        shown = IO::Memory.new
        Process.run("/usr/bin/codesign", ["-dv", app.to_s], error: shown)
        shown.to_s.should contain("Identifier=com.kellyredding.berth.docs\n")
      end
    end

    it "#{where}, asks for the release identity with Berth's names and pin" do
      SpecHelper.sandbox do |sandbox|
        script = installed ? installed_script(sandbox) : File.join(REPO, "bin/lib/sign-app.sh")
        app = bundle(sandbox).to_s
        unset = sign(sandbox, script, ["op", app], {"BERTH_SIGNING_OP_ACCOUNT" => "", "BERTH_SIGNING_OP_ITEM" => nil} of String => String?)
        unset.exit_code.should eq(2)
        unset.stderr.should contain("BERTH_SIGNING_OP_ACCOUNT is not set.")
        unset.stderr.should contain("BERTH_SIGNING_OP_ITEM is not set.")

        no_op = sign(sandbox, script, ["op", app])
        no_op.exit_code.should eq(1)
        no_op.stderr.should contain("1Password's CLI (op) isn't installed at this machine, so nothing can provide " \
                                    "what Berth's site apps needs.")
      end
    end
  end
end
