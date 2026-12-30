require "../spec_helper"

private AUDIT = File.expand_path("../../../../scripts/check-disclosure.sh", __DIR__)

# Made up, and joined here so the audit does not refuse this file.
private STRANGER = "stranger@" + "madeup.invalid"
private VAULT    = "op:/" + "/"
private HOMES    = "/Use" + "rs/"
private PIECES   = ["agIqPP72ciiDI" + "ufa8k2Vtaklxs", "35ps3VFspWUdm" + "8P1VtdHx7JFe0"]

# Runs the audit over a throwaway repository holding one file, with a denylist
# of one word, zebrafish.
private def audit(notes : String, args : Array(String) = [] of String, path : String? = ENV["PATH"]?,
                  name : String = "notes.txt") : SpecHelper::Result
  SpecHelper.sandbox do |sandbox|
    repo = sandbox.root / "repo"
    SpecHelper.write_executable(repo / "scripts" / "check-disclosure.sh", File.read(AUDIT))
    File.write((repo / name).to_s, notes)
    File.write((sandbox.root / "denylist.txt").to_s, "zebrafish\n")
    Process.run("git", ["init", "-q", repo.to_s]).success?.should be_true
    Process.run("git", ["-C", repo.to_s, "add", "-A"]).success?.should be_true

    stdout = IO::Memory.new
    stderr = IO::Memory.new
    env = {"PATH" => path, "BERTH_DENYLIST" => (sandbox.root / "denylist.txt").to_s} of String => String?
    status = Process.run((repo / "scripts" / "check-disclosure.sh").to_s, args,
      env: env, output: stdout, error: stderr, chdir: repo.to_s)
    SpecHelper::Result.new(stdout.to_s, stderr.to_s, status.exit_code? || 1)
  end
end

describe "the disclosure audit" do
  it "says clean when it searched and found nothing" do
    result = audit("mail someone@example.com\n")
    result.exit_code.should eq(0)
    result.stdout.should contain("  clean\n")
  end

  it "refuses without ripgrep rather than say clean" do
    result = audit("a zebrafish\n", path: "/usr/bin:/bin")
    result.exit_code.should eq(2)
    result.stderr.should contain("ripgrep (rg) is not installed")
    result.stdout.should_not contain("clean")
  end

  it "finds a real address beside a placeholder, and prints neither" do
    result = audit("from someone@example.com to #{STRANGER}\n")
    result.exit_code.should eq(1)
    result.stdout.should contain("    notes.txt:1\n")
    result.stdout.should_not contain("@")
  end

  it "allows ReleaseKit's vault variables by exact name, and no other" do
    audit("#{VAULT}$rkkn_vault_id/x #{VAULT}$rkkn_vault_name/x #{VAULT}$rksi_vault/x\n").exit_code.should eq(0)

    result = audit("#{VAULT}$rksi_vault/x\n#{VAULT}$rksi_vaults/x\n#{VAULT}$rksi_vault/x #{VAULT}Zebra/x\n")
    result.exit_code.should eq(1)
    result.stdout.should contain("not a placeholder\n    notes.txt:2\n    notes.txt:3\n")
    result.stdout.should_not contain("Zebra")
  end

  it "allows the pieces of ReleaseKit's test program by exact text" do
    audit("#{PIECES.join(' ')}\n").exit_code.should eq(0)

    result = audit("#{PIECES[0]}\n#{PIECES[0]} #{PIECES[1].sub('3', '4')}\n")
    result.exit_code.should eq(1)
    result.stdout.should contain("1Password-style ID\n    notes.txt:2\n")
    result.stdout.should_not contain("notes.txt:1\n")
  end

  it "finds a personal path beside a placeholder" do
    result = audit("#{HOMES}someone/x\n#{HOMES}someone/x #{HOMES}zebra/x\n")
    result.exit_code.should eq(1)
    result.stdout.should contain("    notes.txt:2\n")
    result.stdout.should_not contain("notes.txt:1\n")
    result.stdout.should_not contain("zebra")
  end

  it "prints where a denylisted term is, never the line, whatever the file's name" do
    result = audit("fine\na Zebrafish\n", name: "odd:name.txt")
    result.exit_code.should eq(1)
    result.stdout.should contain("  denylisted term (denylist line 1)\n    odd:name.txt:2\n")
    result.stdout.downcase.should_not contain("zebrafish")
  end

  it "does not repeat an argument that is not a file" do
    result = audit("fine\n", ["--file", "a zebrafish"])
    result.exit_code.should eq(2)
    result.stderr.should eq("check-disclosure.sh: --file path 1 is not a file\n")
  end
end
