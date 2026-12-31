# _plugins/highlight_code.rb
# Converts line-local `==text==` markers inside fenced code blocks (`pre code`)
# into `<span class="code-highlight">...</span>` and strips raw markers from search.json.
require 'nokogiri'

module TechWithZHighlight
  TOKEN_RE = %r{
    <span[^>]*class="[^"]*\bo\b[^"]*"[^>]*>==</span>
    ([^\n]+?)
    <span[^>]*class="[^"]*\bo\b[^"]*"[^>]*>==</span>
  }x

  PLAIN_RE = /(?<![A-Za-z0-9+\/=])==(?!=)([^\n]+?)(?<!=)==(?![A-Za-z0-9+\/=])/
  SPAN_OPEN_RE = /<span\b/i
  SPAN_CLOSE_RE = /<\/span>/i

  def self.balanced_spans?(fragment)
    fragment.scan(SPAN_OPEN_RE).size == fragment.scan(SPAN_CLOSE_RE).size
  end

  def self.looks_like_operator_or_banner?(inner)
    stripped = inner.strip
    stripped.empty? || stripped.match?(/\A=+\z/)
  end

  def self.highlight_code_html(html)
    html.lines.map do |line|
      next line unless line.include?('==')

      out = line.gsub(TOKEN_RE) do |full|
        inner = Regexp.last_match(1)
        if looks_like_operator_or_banner?(inner) || !balanced_spans?(inner)
          full
        else
          %(<span class="code-highlight">#{inner}</span>)
        end
      end

      out.gsub(PLAIN_RE) do |full|
        inner = Regexp.last_match(1)
        # Skip whitespace-padded equality operators (e.g. `a == b ... c == d`)
        if looks_like_operator_or_banner?(inner) || inner.start_with?(' ') && inner.end_with?(' ') || !balanced_spans?(inner)
          full
        else
          %(<span class="code-highlight">#{inner}</span>)
        end
      end
    end.join
  end
end

Jekyll::Hooks.register [:documents, :pages], :post_render do |doc|
  next unless doc.output && doc.output.include?('==')

  # Strip raw `==...==` highlight markers from Chirpy's search index JSON
  if doc.output_ext == '.json' && doc.url.end_with?('search.json')
    doc.output = doc.output.gsub(/(?<![A-Za-z0-9+\/=])==(?!=)((?:\\.|[^"\r\n\\]){2,}?)(?<!=)==(?![A-Za-z0-9+\/=])/, '\1')
    next
  end

  next unless doc.output_ext == '.html'

  parsed_doc = Nokogiri::HTML::Document.parse(doc.output) { |config| config.recover }
  changed = false

  parsed_doc.css('td.rouge-code pre, pre code').each do |code_block|
    original = code_block.inner_html
    next unless original.include?('==')

    updated = TechWithZHighlight.highlight_code_html(original)
    if updated != original
      code_block.inner_html = updated
      changed = true
    end
  end

  doc.output = parsed_doc.to_html if changed
end
