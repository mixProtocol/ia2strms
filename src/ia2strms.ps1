<#
.SYNOPSIS
Splits an online XML file based on object attributes, creating .strm files
prefixed with the source URL's path, and ensuring Unix-style forward slashes in content.

.DESCRIPTION
This script retrieves an XML file from a given URL, selects all <file> nodes,
and creates a separate .strm file for each node. The file content is the
value of the name attribute, prefixed by the URL path, with all path separators
standardized to forward slashes (/).

.PARAMETER XmlUrl
The URL of the remote XML file to be downloaded and processed.

.EXAMPLE
.\Split-XmlWithUrlPrefix.ps1 -XmlUrl "https://server.com/media/playlists/videos.xml"
#>
param(
    [Parameter(Mandatory=$true)]
    [string]$XmlUrl
)

# --- Configuration Variables ---
$OutputDirectory = Join-Path -Path (Split-Path -Parent $MyInvocation.MyCommand.Definition) -ChildPath "StreamFiles"
$XPath = "//file"
$NameAttribute = "name"
# Target separator is explicitly set to forward slash (/)
$TargetSeparator = '/'

# --- Script Logic ---

Write-Host "--- XML File Splitter (Forcing Unix/URL Path Style) ---"
Write-Host "URL to process: $XmlUrl"

# 1. Parse the URL to extract the path for the prefix
try {
    # Use the [uri] type accelerator to parse the URL
    $UriObject = New-Object -TypeName System.Uri -ArgumentList $XmlUrl
    $SourcePath = $UriObject.AbsolutePath
    $SourcePathPrefix = Split-Path -Path $SourcePath -Parent
    
    # Ensure the prefix ends with a forward slash (/) as this is derived from a URL path
    if (-not $SourcePathPrefix.EndsWith('/')) {
        $SourcePathPrefix += '/'
    }
    
    Write-Host "Content Prefix derived from URL Path: $SourcePathPrefix" -ForegroundColor Yellow
    
} catch {
    Write-Host "ERROR: Invalid URL format or failure during parsing." -ForegroundColor Red
    return
}

# 2. Create the output directory
if (-not (Test-Path -Path $OutputDirectory)) {
    Write-Host "Creating output directory: $OutputDirectory"
    New-Item -Path $OutputDirectory -ItemType Directory | Out-Null
}

# 3. Download and Parse the XML content
Write-Host "Downloading and parsing XML content..."
try {
    [xml]$XmlData = Invoke-RestMethod -Uri $XmlUrl
}
catch {
    Write-Host "ERROR: Could not retrieve XML from $XmlUrl. $($_.Exception.Message)" -ForegroundColor Red
    return
}

# 4. Select the target nodes/objects
try {
    $Nodes = Select-Xml -Xml $XmlData -XPath $XPath
}
catch {
    Write-Host "ERROR: Failed to parse XML structure. Check the XPath query: '$XPath'" -ForegroundColor Red
    return
}

# 5. Loop through each selected node and write the file
$FileCount = 0
Write-Host "Found $($Nodes.Count) objects. Creating files..."

foreach ($Node in $Nodes) {
    $FileNameBase = $Node.Node.$NameAttribute

    if (-not [string]::IsNullOrWhiteSpace($FileNameBase)) {
        
        # --- Generate File Content ---
        # The content is the URL Path Prefix followed by the attribute value
        $Content = "$SourcePathPrefix$FileNameBase"

        # --- Normalization Step ---
        # Replace all occurrences of either forward or backward slashes with the target forward slash (/)
        $Content = $Content -replace '[/\\]', $TargetSeparator
        
        # Sanitize the name for use as a filename
        $SafeFileNameBase = $FileNameBase -replace '[\\/:*?"<>|]', '_'
        
        # Construct the final filename and path
        $FileName = "$($SafeFileNameBase).strm"
        $OutputPath = Join-Path -Path $OutputDirectory -ChildPath $FileName
        
        # Write the content to the new file
        $Content | Set-Content -Path $OutputPath -Force
        $FileCount++
    }
}

Write-Host "---"
Write-Host "Processing Complete." -ForegroundColor Green
Write-Host "Successfully created $FileCount .strm files in $OutputDirectory" -ForegroundColor Green