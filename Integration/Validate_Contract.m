function [ok, msg] = Validate_Contract(fields, data, n)
%VALIDATE_CONTRACT  Check that data has every contract field, n samples each, all finite.
%   [ok, msg] = Validate_Contract(contract.powertrain.outputs, pt, n)
missing = {}; badSize = {}; nonFinite = {};
for k = 1:numel(fields)
    f = fields{k};
    if ~isfield(data, f), missing{end+1} = f; continue; end %#ok<AGROW>
    x = data.(f);
    if numel(x) ~= n, badSize{end+1} = f; end %#ok<AGROW>
    if ~all(isfinite(double(x(:)))), nonFinite{end+1} = f; end %#ok<AGROW>
end
ok = isempty(missing) && isempty(badSize) && isempty(nonFinite);
if ok
    msg = sprintf('OK (%d/%d fields, %d samples each, all finite)', numel(fields), numel(fields), n);
else
    msg = sprintf('FAILED - missing: %s | wrong length: %s | non-finite: %s', ...
        strjoin(missing, ', '), strjoin(badSize, ', '), strjoin(nonFinite, ', '));
end
end
