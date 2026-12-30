require "../spec_helper"

private AUDIT = File.expand_path("../../../../scripts/check-disclosure.sh", __DIR__)

# Made up, and joined here so the audit does not refuse this file.
private STRANGER = "stranger@" + "madeup.invalid"
private VAULT    = "op:/" + "/"
private ACCOUNT  = ".1pass" + "word.com"
private HOMES    = "/Use" + "rs/"
private PIECES   = ["agIqPP72ciiDI" + "ufa8k2Vtaklxs", "35ps3VFspWUdm" + "8P1VtdHx7JFe0"]

# Runs the audit over a throwaway repository holding one file, in a HOME whose
# denylist has one word, zebrafish.
private def audit(lines : Array(String), name : String = "notes.txt", denylist : String? = nil) : SpecHelper::Result
  SpecHelper.sandbox do |sandbox|
    repo = sandbox.root / "repo"
    SpecHelper.write_executable(repo / "scripts" / "check-disclosure.sh", File.read(AUDIT))
    Dir.mkdir_p((repo / name).parent)
    File.write(repo / name, lines.join('\n') + "\n")
    Dir.mkdir_p(sandbox.root / ".berth")
    File.write(sandbox.root / ".berth" / "denylist.txt", "zebrafish\n")
    File.write(sandbox.root / "other.txt", denylist) if denylist
    Process.run("git", ["init", "-q", repo.to_s]).success?.should be_true

    stdout = IO::Memory.new
    stderr = IO::Memory.new
    env = {
      "HOME"               => sandbox.root.to_s,
      "BERTH_DENYLIST"     => denylist ? (sandbox.root / "other.txt").to_s : nil,
      "RK_NO_PRIVATE_LIST" => nil,
    } of String => String?
    status = Process.run((repo / "scripts" / "check-disclosure.sh").to_s,
      env: env, output: stdout, error: stderr, chdir: repo.to_s)
    SpecHelper::Result.new(stdout.to_s, stderr.to_s, status.exit_code? || 1)
  end
end

# Of a file holding each of `fine` and then each of `private_ones`, a line each,
# only the second are found, and only as `kind`.
private def expect_kind(kind : String, private_ones : Array(String), fine : Array(String),
                        name : String = "notes.txt") : Nil
  result = audit(fine + private_ones, name)
  places = private_ones.map_with_index(fine.size + 1) { |_, line| "    #{name}:#{line}\n" }.join
  result.stdout.should contain("as it is now\n\n  #{kind}\n#{places}  denylisted term: 1 on ~/.berth/denylist.txt\n")
  result.exit_code.should eq(1)
end

describe "the disclosure audit" do
  it "finds an email address off the example domains" do
    expect_kind("email address not on example.com, .org or .net", [STRANGER],
      ["someone@example.com", "someone@mail.example.org", "icon@2x.png"])
  end

  it "finds a 1Password vault that is not a placeholder" do
    vaults = ["V", "VAULT", "<vault>", "…", "Vault", "Example Vault", "Work", "Personal", "[^/]+", "(?:V|W)",
              "$rkkn_vault_id", "$rkkn_vault_name", "$rksi_vault"]
    expect_kind("1Password reference to a vault that is not a placeholder",
      ["#{VAULT}Zebra/x", "#{VAULT}work/x", "#{VAULT}$rksi_vaults/x"], vaults.map { |vault| "#{VAULT}#{vault}/x" })
  end

  it "finds a 1Password account address that is not a placeholder" do
    expect_kind("1Password account address that is not a placeholder", ["zebra#{ACCOUNT}", "my#{ACCOUNT}"],
      ["example#{ACCOUNT}", "<account>#{ACCOUNT}"])
  end

  it "finds a 1Password-style ID, but no word, number or piece of ReleaseKit's test program" do
    expect_kind("26-character 1Password-style ID", [PIECES[0].sub('a', 'b'), PIECES[1].sub('3', '4')],
      PIECES + [("A".."Z").join, "0123456789" * 2 + "012345"])
  end

  it "finds a personal path" do
    expect_kind("personal path under /Users or /home", ["#{HOMES}zebra/x"],
      ["me", "you", "someone", "Shared", "<name>"].map { |folder| "#{HOMES}#{folder}/x" })
  end

  it "finds a real host in a fixture or the starter config, and nowhere else" do
    kind = "host on a real domain in a fixture or the starter config"
    hosts = [%("https://zebra.madeup.dev/"), %("*.madeup.dev")]
    fine = [%("https://docs.example.com/"), %("*.example.com"), %("https://sso.madeup.test/"),
            %("example#{ACCOUNT}"), %("com.kellyredding.berth.mail")]
    expect_kind(kind, hosts, fine, "tools/fixtures/config.json")
    expect_kind(kind, hosts, fine, "config/starter.json")

    elsewhere = audit(hosts)
    elsewhere.stdout.should end_with("\nclean\n")
    elsewhere.exit_code.should eq(0)
  end

  it "reads the denylist in ~/.berth, or the one BERTH_DENYLIST names, as patterns in any case" do
    own = audit(["fine", "a Zebrafish"])
    own.stdout.should contain("\n  denylisted term (line 1 of the list)\n    notes.txt:2\n")
    own.exit_code.should eq(1)

    named = audit(["a zebrafish", "a Wombat.den", "a wombat-den"], denylist: "# made up\nwombat.den\n")
    named.stdout.should contain("as it is now\n\n  denylisted term (line 2 of the list)\n    notes.txt:2\n    notes.txt:3\n  denylisted term: 1 on $BERTH_DENYLIST\n")
    named.stdout.downcase.should_not contain("wombat")
    named.exit_code.should eq(1)
  end

  it "finds the word an entry with an escaped dot stands for" do
    result = audit(["a wombat-den", "a Wombat.den"], denylist: "wombat\\.den\n")
    result.stdout.should contain("\n  denylisted term (line 1 of the list)\n    notes.txt:2\n  denylisted term: 1 on $BERTH_DENYLIST\n")
    result.stdout.downcase.should_not contain("wombat")
    result.exit_code.should eq(1)
  end

  it "still finds an entry as it is written" do
    result = audit(["a wom(bat)den", "a wom-batden"], denylist: "wom(bat)den\n")
    result.stdout.should contain("\n  denylisted term (line 1 of the list)\n    notes.txt:1\n  denylisted term: 1 on $BERTH_DENYLIST\n")
    result.exit_code.should eq(1)
  end

  it "refuses an entry that is no pattern, naming its line and never it" do
    result = audit(["fine"], denylist: "# made up\nwombat(\n")
    result.stderr.should contain("line 2 of the list of private words, $BERTH_DENYLIST, isn't a pattern rg can search for")
    result.stderr.should_not contain("wombat")
    result.stdout.should_not contain("clean")
    result.exit_code.should eq(2)
  end
end
