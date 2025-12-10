<#
.SYNOPSIS
Splits an online XML file, filtering objects by a wildcard filespec before creating .strm files.

.DESCRIPTION
This script retrieves an XML file, selects all <file> nodes, and creates a separate .strm file
only if the object's 'name' attribute matches the provided wildcard pattern (FileSpec). The
file content is the full stream URL (scheme + host + path prefix + name attribute), with all
path separators standardized to forward slashes (/).

.PARAMETER XmlUrl
The URL of the remote XML file to be downloaded and processed.

.PARAMETER FileSpec
The wildcard pattern used to match the 'name' attribute of the XML objects (e.g., 'video*.mp4').

.EXAMPLE
# Only process XML objects where the name attribute starts with 'clip'
.\Split-XmlWithUrlPrefix.ps1 -XmlUrl "https://server.com/api/list.xml" -FileSpec "clip*.mp4"

.EXAMPLE
# Only process XML objects where the name attribute contains 'trailer'
.\Split-XmlWithUrlPrefix.ps1 -XmlUrl "https://server.com/api/list.xml" -FileSpec "*trailer*"
#>
param(
    [Parameter(Mandatory=$true)]
    [string]$XmlUrl,

    [Parameter(Mandatory=$true)]
    [string]$FileSpec
)

# --- Configuration Variables ---
$OutputDirectory = Join-Path -Path (Split-Path -Parent $MyInvocation.MyCommand.Definition) -ChildPath "StreamFiles"
$XPath = "//file"
$NameAttribute = "name"
$TargetSeparator = '/'

# --- Script Logic ---

Write-Host "--- XML File Splitter (Filtering by Wildcard) ---"
Write-Host "Source URL: $XmlUrl"
Write-Host "File Specification: $FileSpec" -ForegroundColor Yellow

# 1. Parse the URL to extract all components (Scheme, Authority/Host, and Path)
try {
    # Use the [uri] type accelerator to parse the URL
    $UriObject = New-Object -TypeName System.Uri -ArgumentList $XmlUrl
    
    # 1a. Get the base for the stream URL (e.g., "https://server.com")
    $StreamUrlBase = "$($UriObject.Scheme)://$($UriObject.Authority)"
    
    # 1b. Get the path prefix (e.g., "/api/playlists/")
    $SourcePath = $UriObject.AbsolutePath
    $SourcePathPrefix = Split-Path -Path $SourcePath -Parent
    
    # Ensure the prefix ends with a forward slash (/)
    if (-not $SourcePathPrefix.EndsWith('/')) {
        $SourcePathPrefix += '/'
    }
    
    Write-Host "Stream URL Base: $StreamUrlBase" -ForegroundColor Cyan
    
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
Write-Host "Found $($Nodes.Count) total objects. Applying filter..."

foreach ($Node in $Nodes) {
    $FileNameBase = $Node.Node.$NameAttribute

    if (-not [string]::IsNullOrWhiteSpace($FileNameBase)) {
        
        # *** NEW FILTERING LOGIC ***
        # Check if the name attribute matches the user-provided wildcard FileSpec
        if ($FileNameBase -like $FileSpec) {
            
            # --- Generate File Content (FULL URL) ---
            $Content = "$StreamUrlBase$SourcePathPrefix$FileNameBase"

            # --- Normalization Step ---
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
}

Write-Host "---"
Write-Host "Processing Complete." -ForegroundColor Green
Write-Host "Successfully created $FileCount .strm files matching '$FileSpec' in $OutputDirectory" -ForegroundColor Green