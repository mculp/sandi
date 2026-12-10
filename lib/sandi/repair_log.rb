# frozen_string_literal: true

module Sandi
  # Formats and prints per-file autocorrect progress lines to an output stream.
  class RepairLog
    def initialize(path:, out:)
      @path, @out = path, out
    end

    def start(counts)
      out.puts("autocorrect: #{path} #{counts.sort.map { |name, count| "#{name} #{count}" }.join(", ")}")
    end

    def rejected(model:, number:, why:)
      out.puts("  #{model} try #{number}: rejected: #{why.lines.first.strip.chomp(":")}")
    end

    def kept(model:, number:, from:, to:)
      out.puts("  #{model} try #{number}: kept: #{from} -> #{to} offenses")
    end

    def partly_fixed(left) = out.puts("  partly fixed: #{path} has #{left} left")
    def not_fixed = out.puts("  not fixed: #{path} is as it was")

    private

    attr_reader :path, :out
  end
end
