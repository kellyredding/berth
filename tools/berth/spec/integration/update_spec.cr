require "../spec_helper"

# Runs `berth update WORDS` from an installed CLI whose releasekit-update is a
# stand-in doing `body`. ReleaseKit's forwarder test holds the hand-over
# itself; these hold what Berth does once the update has ended.
private def update(sandbox : SpecHelper::Sandbox, body : String, words : Array(String) = [] of String,
                   env : Hash(String, String?) = {} of String => String?) : SpecHelper::Result
  cli = SpecHelper.install_cli(sandbox, body)
  SpecHelper.run(sandbox, ["update"] + words, env, binary: cli.to_s)
end

private INSTALLS = <<-SH
  echo "helper $*"
  echo "from update: ${BERTH_INSTALL_FROM_UPDATE:-no}"
  echo '{"commit": "new"}' > "$BERTH_ROOT/installed-manifest.json"
  SH

describe "berth update" do
  it "hands its words to releasekit-update, then rebuilds every site app from the installed template" do
    SpecHelper.sandbox do |sandbox|
      sandbox.write_template
      result = update(sandbox, INSTALLS, ["--version", "0.2.0", "--force"])
      result.exit_code.should eq(0), result.stderr
      result.stdout.should start_with("helper --version 0.2.0 --force\nfrom update: 1\nbuilt Docs: ")
      result.stderr.should contain("Rebuilding every site app from the new template (berth sites build --all)")
      sandbox.calls("sign").size.should eq(1)
      Dir.children(sandbox.applications.to_s).sort.should eq(["Docs.app", "Mail.app"])
    end
  end

  it "rebuilds nothing and says nothing when the update installed nothing or failed" do
    SpecHelper.sandbox do |sandbox|
      sandbox.write_template
      unchanged = update(sandbox, %(echo "Berth is up to date"), ["--preview"])
      unchanged.exit_code.should eq(0)
      unchanged.stdout.should eq("Berth is up to date\n")
      unchanged.stderr.should be_empty

      failed = update(sandbox, "#{INSTALLS}\nexit 7")
      failed.exit_code.should eq(7)
      failed.stderr.should be_empty
      sandbox.calls("sign").should be_empty
    end
  end

  it "says how to rebuild without the signing variables, never signing ad hoc" do
    SpecHelper.sandbox do |sandbox|
      result = update(sandbox, INSTALLS, env: {"BERTH_SIGNING_OP_ACCOUNT" => nil, "BERTH_SIGNING_OP_ITEM" => ""} of String => String?)
      result.exit_code.should eq(0)
      result.stderr.should contain("installed, but site apps were not rebuilt: signing them needs the Berth release " \
                                   "identity from 1Password, named by BERTH_SIGNING_OP_ACCOUNT and BERTH_SIGNING_OP_ITEM")
      result.stderr.should contain("export BERTH_SIGNING_OP_ITEM='op://<vault>/<item>'")
      result.stderr.should contain("Set them in your shell profile, then run `berth sites build --all`.")
      sandbox.calls("sign").should be_empty
    end
  end

  it "says a rebuild that failed left the site apps as they were, the install itself having worked" do
    SpecHelper.sandbox do |sandbox|
      sandbox.write_template
      result = update(sandbox, INSTALLS, env: {"FAKE_SIGN_EXIT" => "1"} of String => String?)
      result.exit_code.should eq(0)
      result.stderr.should contain("berth: installed, but site apps were not rebuilt: signing failed (exit 1); nothing was installed")
      result.stderr.should contain("Run `berth sites build --all` to rebuild them.")
    end
  end

  it "has nothing to rebuild when the config has no sites" do
    SpecHelper.sandbox do |sandbox|
      sandbox.write_config(%({"version": 1, "sites": {}}))
      result = update(sandbox, INSTALLS)
      result.exit_code.should eq(0)
      result.stderr.should eq("berth: the config has no sites, so there are no site apps to rebuild.\n")
    end
  end
end
