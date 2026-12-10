# frozen_string_literal: true

require_relative "method_inventory"
require_relative "test_runner"

module Sandi
  # Reads and writes project files relative to a root directory.
  class FileStore
    def initialize(root:) = @root = root

    def read(path) = File.read(File.join(root, path))
    def write(path:, text:) = File.write(File.join(root, path), text)

    private

    attr_reader :root
  end

  # Measures offending files and judges whether a candidate rewrite reduces counts without regressions.
  class Checks
    TAIL = TestRunner::TAIL

    def initialize(store:, rules:, runner:, inventory: MethodInventory.new)
      @store, @rules, @runner, @inventory = store, rules, runner, inventory
    end

    def offending = counters.flat_map { |rule| rule.tally.keys.map(&:first) }.uniq.sort
    def problems(path) = counters.flat_map { |rule| rule.problems(path) }
    def counts(path) = counters.map { |rule| rule.tally.of(path) }.reduce({}, :merge)
    def reset = (@counters = nil)

    def verdict(path:, before:, original:)
      after = counts(path)
      rose(before: before, after: after) || still(before: before, after: after) ||
        inventory.lost(original: original, rewrite: store.read(path)) || runner.failure
    end

    private

    attr_reader :store, :rules, :runner, :inventory

    def counters = @counters ||= rules.call.each(&:prepare)

    def rose(before:, after:)
      names = after.select { |name, count| count > before.fetch(name, 0) }
      names.map { |name, count| "#{name} rose from #{before.fetch(name, 0)} to #{count}" }.join(", ") unless names.empty?
    end

    def still(before:, after:)
      return if after.values.sum < before.values.sum
      "it still has #{plural(after.values.sum)}, and it had #{before.values.sum}"
    end

    def plural(count) = "#{count} offense#{"s" unless count == 1}"
  end
end
