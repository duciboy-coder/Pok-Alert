# frozen_string_literal: true

require 'open3'
require 'uri'
require 'json'

module PokeAlert
  class Fetcher
    USER_AGENT = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
    MARKER = '___POKEALERT_HTTP_STATUS___'

    def self.get(url, timeout: 14, accept: 'application/json, text/html, */*;q=0.8', http11: false)
      cmd = [
        'curl',
        '-sS',
        '-L',
        '--compressed',
        '--max-time', timeout.to_s,
        '--connect-timeout', '8',
        '-A', USER_AGENT,
        '-H', "Accept: #{accept}",
        '-H', 'Accept-Language: fr-CH,fr;q=0.9,de-CH;q=0.7,en;q=0.6',
        '-w', "\n#{MARKER}%{http_code}"
      ]
      cmd << '--http1.1' if http11
      cmd << url

      out, err, status = Open3.capture3(*cmd)
      unless status.success?
        # Retry automatically over HTTP/1.1 if server resets HTTP/2 stream (curl exit code 92)
        if !http11 && status.exitstatus == 92
          return get(url, timeout: timeout, accept: accept, http11: true)
        end

        return {
          ok: false,
          code: 0,
          body: '',
          error: clean_error(err)
        }
      end

      idx = out.rindex(MARKER)
      if idx
        body = out[0, idx].sub(/\r?\n\z/, '')
        code = out[(idx + MARKER.length)..-1].to_s.strip.to_i
      else
        body = out
        code = 200
      end
      body = body.force_encoding('UTF-8').scrub('')

      blocked = code == 429 ||
                ((code == 403 || code == 503) &&
                 body.match?(/cloudflare|datadome|akamai|incapsula|captcha|attention\s+required|just\s+a\s+moment|access\s+denied|bot\s+detection/i))

      {
        ok: code >= 200 && code < 300 && !blocked,
        code: code,
        blocked: blocked,
        body: body,
        error: blocked ? "Protection anti-bot (HTTP #{code})" : (code >= 400 ? "HTTP #{code}" : nil)
      }
    rescue StandardError => e
      { ok: false, code: 0, blocked: false, body: '', error: e.message }
    end

    def self.post_json(url, payload, timeout: 10, http11: false)
      cmd = [
        'curl',
        '-sS',
        '-L',
        '--max-time', timeout.to_s,
        '--connect-timeout', '8',
        '-A', 'PokeAlertCH/1.0',
        '-X', 'POST',
        '-H', 'Content-Type: application/json; charset=utf-8',
        '-d', payload.to_json,
        '-w', "\n#{MARKER}%{http_code}"
      ]
      cmd << '--http1.1' if http11
      cmd << url

      out, err, status = Open3.capture3(*cmd)
      unless status.success?
        if !http11 && status.exitstatus == 92
          return post_json(url, payload, timeout: timeout, http11: true)
        end
        return { ok: false, code: 0, body: '', error: clean_error(err) }
      end

      idx = out.rindex(MARKER)
      if idx
        body = out[0, idx].sub(/\r?\n\z/, '').force_encoding('UTF-8').scrub('')
        code = out[(idx + MARKER.length)..-1].to_s.strip.to_i
      else
        body = out.to_s.force_encoding('UTF-8').scrub('')
        code = 200
      end

      error_msg = nil
      if code >= 400
        snippet = body.strip.gsub(/\s+/, ' ')[0, 160]
        error_msg = snippet.empty? ? "HTTP #{code}" : "HTTP #{code} (#{snippet})"
      end

      { ok: code >= 200 && code < 300, code: code, body: body, error: error_msg }
    rescue StandardError => e
      { ok: false, code: 0, body: '', error: e.message }
    end

    def self.clean_error(err)
      msg = err.to_s.strip
      return 'Délai dépassé (timeout)' if msg.include?('timed out') || msg.include?('Operation timed out')
      return 'Domaine introuvable (DNS)' if msg.include?('Could not resolve host')
      return 'Connexion refusée / hors ligne' if msg.include?('Failed to connect') || msg.include?('Could not connect')

      msg.empty? ? 'Erreur réseau' : msg[0, 140]
    end
  end
end
