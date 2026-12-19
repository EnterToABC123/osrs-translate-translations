param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[A-Za-z0-9._-]+$')]
    [string] $Version,

    [string] $Revision,

    [string] $Repository = 'EnterToABC123/osrs-translate-translations'
)

$ErrorActionPreference = 'Stop'
$repositoryRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($Revision)) {
    $Revision = (& git -C $repositoryRoot rev-parse HEAD).Trim()
}
if ($Revision -notmatch '^[a-fA-F0-9]{40}$') {
    throw 'Revision deve ser o SHA completo de um commit que contenha os JSONs publicados.'
}
if ($Repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') {
    throw 'Repository deve usar o formato proprietario/repositorio.'
}

$requiredFiles = @(
    'translations.json',
    'translations_skills.json',
    'translations_quests.json',
    'translations_items.json',
    'translations_menu.json',
    'translations_overhead.json',
    'translations_game_message.json',
    'translations_welcome.json',
    'translations_settings.json'
)

$languages = [ordered]@{}
$languageDirectories = Get-ChildItem -LiteralPath $repositoryRoot -Directory |
    Where-Object { $_.Name -notin @('scripts', 'correcao') } |
    Sort-Object Name

foreach ($languageDirectory in $languageDirectories) {
    $files = [ordered]@{}
    foreach ($fileName in $requiredFiles) {
        $filePath = Join-Path $languageDirectory.FullName $fileName
        if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
            throw "Arquivo obrigatorio ausente: $filePath"
        }

        $files[$fileName] = [ordered]@{
            url = "https://raw.githubusercontent.com/$Repository/$Revision/$($languageDirectory.Name)/$fileName"
            sha256 = (Get-FileHash -LiteralPath $filePath -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    }

    $languages[$languageDirectory.Name] = [ordered]@{
        files = $files
    }
}

if ($languages.Count -eq 0) {
    throw 'Nenhuma pasta de idioma encontrada.'
}

# El JSON se escribe a mano con sangría de 2 espacios: ConvertTo-Json de Windows PowerShell 5.1 alinea
# las columnas de forma distinta a PowerShell 7 y cambiaba todas las líneas del manifiesto en cada versión.
# (Las URL, versiones, nombres de carpeta y hashes no llevan comillas ni barras invertidas: se validan arriba.)
$lines = New-Object System.Collections.Generic.List[string]
$lines.Add('{')
$lines.Add('  "schemaVersion": 1,')
$lines.Add("  ""version"": ""$Version"",")
$lines.Add('  "languages": {')
$languageNames = @($languages.Keys)
for ($l = 0; $l -lt $languageNames.Count; $l++) {
    $languageName = $languageNames[$l]
    $lines.Add("    ""$languageName"": {")
    $lines.Add('      "files": {')
    $fileNames = @($languages[$languageName].files.Keys)
    for ($f = 0; $f -lt $fileNames.Count; $f++) {
        $entry = $languages[$languageName].files[$fileNames[$f]]
        $lines.Add("        ""$($fileNames[$f])"": {")
        $lines.Add("          ""url"": ""$($entry.url)"",")
        $lines.Add("          ""sha256"": ""$($entry.sha256)""")
        $lines.Add('        }' + $(if ($f -lt $fileNames.Count - 1) { ',' } else { '' }))
    }
    $lines.Add('      }')
    $lines.Add('    }' + $(if ($l -lt $languageNames.Count - 1) { ',' } else { '' }))
}
$lines.Add('  }')
$lines.Add('}')
$json = $lines -join "`n"
$null = $json | ConvertFrom-Json  # comprobación: el resultado tiene que ser JSON válido
$manifestPath = Join-Path $repositoryRoot 'manifest.json'
$utf8WithoutBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($manifestPath, "$json`n", $utf8WithoutBom)

Write-Host "Manifesto atualizado: $manifestPath"
