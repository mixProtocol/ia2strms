<#
.SYNOPSIS
Splits an online XML file based on object attributes, creating .strm files
prefixed with the source URL's path.

.DESCRIPTION
This script retrieves an XML file from a given URL, selects specific nodes (now using '//file'),
and creates a separate .strm file for each node. The file content is the
value of the name attribute, prefixed by the URL path (e.g., /path/to/data/).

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
# 1. The destination directory for the new .strm files.
$OutputDirectory = Join-Path -Path (Split-Path -Parent $MyInvocation.MyCommand.Definition) -ChildPath "StreamFiles"

# 2. The XPath query to select the desired objects. (SET TO "//file")
$XPath = "//file"

# 3. The XML attribute containing the name (used for the filename and final content).
$NameAttribute = "name"

# --- Script Logic ---

Write-Host "--- XML File Splitter (URL Path Prefix) ---"
Write-Host "URL to process: $XmlUrl"

# 1. Parse the URL to extract the path for the prefix
try {
    # Use the [uri] type accelerator to parse the URL
    $UriObject = New-Object -TypeName System.Uri -ArgumentList $XmlUrl
    # Extract the path (e.g., "/media/playlists/videos.xml")
    $SourcePath = $UriObject.AbsolutePath
    
    # We want the directory part, so we strip the filename (if present)
    $SourcePathPrefix = Split-Path -Path $SourcePath -Parent
    
    # Ensure it ends with a forward slash for proper prefixing (e.g., /media/playlists/)
    if (-not $SourcePathPrefix.EndsWith('/')) {
        $SourcePathPrefix += '/'
    }
    
    Write-Host "Content Prefix derived from URL Path: $SourcePathPrefix" -ForegroundColor Yellow
    
} catch {
    Write-Host "ERROR: Invalid URL format or failure during parsing." -ForegroundColor Red
    return
}

# 2. Create the output directory if it doesn't exist
if (-not (Test-Path -Path $OutputDirectory)) {
    Write-Host "Creating output directory: $OutputDirectory"
    New-Item -Path $OutputDirectory -ItemType Directory | Out-Null
}

# 3. Download the XML content
Write-Host "Downloading and parsing XML content..."
try {
    # Download content and cast as XML
    [xml]$XmlData = Invoke-RestMethod -Uri $XmlUrl
}
catch {
    Write-Host "ERROR: Could not retrieve XML from $XmlUrl. $($_.Exception.Message)" -ForegroundColor Red
    return
}

# 4. Select the target nodes/objects using the specified XPath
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
    # Access the attribute value directly on the Node object's inner XML object.
    $FileNameBase = $Node.Node.$NameAttribute

    if (-not [string]::IsNullOrWhiteSpace($FileNameBase)) {
        # Sanitize the name for use as a filename
        $SafeFileNameBase = $FileNameBase -replace '[\\/:*?"<>|]', '_'
        
        # Construct the final filename
        $FileName = "$($SafeFileNameBase).strm"
        $OutputPath = Join-Path -Path $OutputDirectory -ChildPath $FileName
        
        # --- Generate File Content ---
        # The content is the URL Path Prefix followed by the attribute value
        $Content = "$SourcePathPrefix$FileNameBase"
        
        # Write the content to the new file
        $Content | Set-Content -Path $OutputPath -Force
        $FileCount++
    }
}

Write-Host "---"
Write-Host "Processing Complete." -ForegroundColor Green
Write-Host "Successfully created $FileCount .strm files in $OutputDirectory" -ForegroundColor Green