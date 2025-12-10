<#
.SYNOPSIS
Splits an online XML file, creates .strm files with content that is the full URL
to the stream file, ensuring Unix-style forward slashes in the path.

.DESCRIPTION
This script retrieves an XML file from a given URL, selects all <file> nodes,
and creates a separate .strm file for each node. The file content is the
full stream URL (scheme + host + path prefix + name attribute), with all
path separators standardized to forward slashes (/).

.PARAMETER XmlUrl
The URL of the remote XML file to be downloaded and processed.

.EXAMPLE
.\Split-XmlWithUrlPrefix.ps1 -XmlUrl "https://server.com/api/playlists/videos.xml"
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

Write-Host "--- XML File Splitter (Generating Full Stream URLs) ---"
Write-Host "Source URL: $XmlUrl"

# 1. Parse the URL to extract all components (Scheme, Authority/Host, and Path)
try {
    # Use the [uri] type accelerator to parse the URL
    $UriObject = New-Object -TypeName System.Uri -ArgumentList $XmlUrl
    
    # 1a. Get the base for the stream URL (e.g., "https://server.com")
    $StreamUrlBase = "$($UriObject.Scheme)://$($UriObject.Authority)"
    Write-Host "Stream URL Base: $StreamUrlBase" -ForegroundColor Cyan

    # 1b. Get the path prefix (e.g., "/api/playlists/")
    $SourcePath = $UriObject.AbsolutePath
    $SourcePathPrefix = Split-Path -Path $SourcePath -Parent
    
    # Ensure the prefix ends with a forward slash (/)
    if (-not $SourcePathPrefix.EndsWith('/')) {
        $SourcePathPrefix += '/'
    }
    
    Write-Host "Path Prefix: $SourcePathPrefix" -ForegroundColor Yellow
    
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
    # Access the attribute value
    $FileNameBase = $Node.Node.$NameAttribute

    if (-not [string]::IsNullOrWhiteSpace($FileNameBase)) {
        
        # --- Generate File Content (FULL URL) ---
        # Content = Scheme + Host + Path Prefix + File Name Base
        $Content = "$StreamUrlBase$SourcePathPrefix$FileNameBase"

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