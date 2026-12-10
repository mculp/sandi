# frozen_string_literal: true

require "fileutils"
require "json"
require "minitest/autorun"
require "stringio"
require "tmpdir"
require_relative "../lib/sandi"
require_relative "fake_jev"
require_relative "fake_model"

# sandi against a tree in a temporary directory, a `rubocop` that reports what each test says, and a Jev and a code
# model on localhost, so that these tests need no gems and make no network calls. The ratchet is what keeps the design
# limits from slipping back, so what it lets through matters.
class SandiCase < Minitest::Test
  attr_reader :root, :tools, :jev_server, :model_server

  def setup
    @root = Dir.mktmpdir("sandi-")
    @tools = File.join(root, ".tools")
    @jev_server = build_offline_server(FakeJev::PATH)
    @model_server = build_offline_server(FakeModel::PATH)
    FileUtils.mkdir_p(tools)
  end

  def teardown
    jev_server.stop
    model_server.stop
    FileUtils.remove_entry(root)
  end

  def out = out_stream.string
  def err = err_stream.string
  def asked_states = jev_server.asked_states.sort_by { |state| JSON.generate(state) }

  # Installs a `rubocop` that reports the cops that fired in each file, one name per offense. RuboCop only reports
  # files it read, so each file is created, empty, unless the test has written it.
  def setup_rubocop(offenses)
    touch_files(offenses.keys)
    install_rubocop(offenses)
  end

  def rubocop_clean(paths) = setup_rubocop(paths.to_h { |path| [path, []] })
  def write_files(files) = files.each { |path, body| write(path, body: body) }

  # A tool on the PATH: a shell script, or a script for the interpreter `shell` names.
  def install(name, script:, shell: "/bin/sh")
    File.write(File.join(tools, name), "#!#{shell}\n#{script}\n")
    File.chmod(0o755, File.join(tools, name))
  end

  def write(path, body:)
    FileUtils.mkdir_p(File.dirname(File.join(root, path)))
    File.write(File.join(root, path), body)
  end

  def script(path, body:) = write(path, body: "#!/usr/bin/env ruby\n#{body}")

  # A .sandi.yml that turns on the guidelines named.
  def guidelines(*names) = write(".sandi.yml", body: guidelines_config(names))
  def guidelines_config(names) = "guidelines:\n#{names.map { |name| "  - #{name}\n" }.join}"

  def setup_tree_files(config:, files:)
    write(".sandi.yml", body: config)
    write_files(files)
    rubocop_clean(files.keys)
  end

  def guided_tree(files:, names:, &noul)
    jev(&noul)
    setup_tree_files(config: guidelines_config(names), files: files)
  end

  def setup_rule_files(rule:, files:) = setup_tree_files(config: "rules:\n  - #{rule}\n", files: files)

  # A file that sandi can read but not write.
  def read_only(path, body:)
    skip "root can write a read-only file" if Process.uid.zero?
    write(path, body: body)
    File.chmod(0o444, File.join(root, path))
  end

  # A Jev on localhost that answers each question with what the block gives for the state and the question's name. The
  # first answers can be HTTP errors instead, one per status given, or whole replies of the test's own, one per reply.
  def jev(statuses: [], replies: [], &noul)
    jev_server.stop
    self.jev_server = build_jev(statuses: statuses, replies: replies, &noul)
  end

  # A Jev that says yes (0.9) to every question about the comments given and no (0.1) to the rest.
  def jev_says_yes_to(*comments) = jev { |state, _name| comments.include?(state["comment"]) ? 0.9 : 0.1 }

  # A code model on localhost that answers each request with what the block gives for it. The first answers can be HTTP
  # errors instead, one per status given, or whole replies of the test's own, one per reply.
  def model(statuses: [], replies: [], &content)
    model_server.stop
    self.model_server = build_model(statuses: statuses, replies: replies, &content)
  end

  # The exit status of `sandi *argv` with only the fake tools on the PATH, only the fake Jev and the fake model to ask,
  # the Jev at `url`, and `key` as the OpenRouter key, or none. Leaves what it said in `out` and `err`.
  def sandi(*argv, key: "test-key", url: jev_url)
    reset_streams
    with_env(sandi_env(key: key, url: url)) { build_cli(argv).call }
  end

  def jev_url = jev_server.url
  def model_url = model_server.url
  def baseline = File.read(File.join(root, ".sandi-baseline.json"))

  # A baseline taken from a tree that looks like this.
  def setup_baseline(offenses)
    setup_rubocop(offenses)
    sandi("--update", "--allow-increase")
  end

  private

  attr_writer :jev_server, :model_server

  def out_stream = @out_stream ||= build_stream
  def err_stream = @err_stream ||= build_stream
  def build_stream = StringIO.new
  def reset_streams = [out_stream, err_stream].each { |stream| stream.truncate(0); stream.rewind }
  def touch_files(paths) = paths.each { |path| write(path, body: "") unless File.exist?(File.join(root, path)) }
  def install_rubocop(offenses) = install("rubocop", script: rubocop_script(offenses))
  def rubocop_script(offenses) = "printf '%s' '#{rubocop_report(offenses)}'\nexit #{offenses.values.flatten.empty? ? 0 : 1}"

  def rubocop_report(offenses)
    files = offenses.map { |path, cops| {"path" => path, "offenses" => cops.map { |cop| {"cop_name" => "Metrics/#{cop}"} }} }
    JSON.generate("metadata" => {"rubocop_version" => "1.87.0"}, "files" => files)
  end

  def build_offline_server(path) = NullServer.new(path)
  def build_jev(statuses:, replies:, &noul) = FakeJev.new(statuses: statuses, replies: replies, &noul)
  def build_model(statuses:, replies:, &content) = FakeModel.new(statuses: statuses, replies: replies, &content)
  def build_cli(argv) = Sandi::CLI.new(argv, root: root, out: out_stream, err: err_stream)

  # The environment `sandi` runs in: the fake tools and nothing else on the PATH, and the fake services to ask.
  def sandi_env(key:, url:)
    {"PATH" => tools, "OPENROUTER_API_KEY" => key, "SANDI_JEV_URL" => url, "SANDI_AUTOCORRECT_URL" => model_url}
  end

  # A nil value unsets the variable for the block.
  def with_env(variables)
    saved = variables.to_h { |name, _value| [name, ENV.fetch(name, nil)] }
    variables.each { |name, value| ENV[name] = value }
    yield
  ensure
    saved.each { |name, value| ENV[name] = value }
  end
end
