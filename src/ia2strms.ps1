<#
.SYNOPSIS
Splits an online XML file, filtering objects by a wildcard filespec before creating .strm files.
Dynamically constructs the required XML filename based on the URL path.

.DESCRIPTION
This script first corrects the base of the XmlUrl for archive.org. It then dynamically determines
the required XML filename (e.g., /IDENTIFIER_files.xml) based on the URL's path structure.
It retrieves the XML, selects all <file> nodes, and creates a separate .strm file
only if the object's 'name' attribute matches the provided wildcard pattern (FileSpec).

.PARAMETER XmlUrl
The URL of the remote XML file to be downloaded and processed. This URL will be corrected
for archive.org and file suffix if necessary.

.PARAMETER FileSpec
The wildcard pattern used to match the 'name' attribute of the XML objects (e.g., 'video*.mp4').

.EXAMPLE
# Corrects: https://archive.org/details/peg-cat-full-series
# Resulting XML URL: https://archive.org/download/peg-cat-full-series/peg-cat-full-series_files.xml
.\Split-XmlWithUrlPrefix.ps1 -XmlUrl "https://archive.org/details/peg-cat-full-series" -FileSpec "*.mp4"

.EXAMPLE
# URL is already correct: https://archive.org/download/peg-cat-full-series/peg-cat-full-series_files.xml
.\Split-XmlWithUrlPrefix.ps1 -XmlUrl "https://archive.org/download/peg-cat-full-series/peg-cat-full-series_files.xml" -FileSpec "*trailer*"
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
$FileSuffix = "_files.xml"
$ArchiveDetailsPrefix = "https://archive.org/details/"
$ArchiveDownloadPrefix = "https://archive.org/download/"

# --- Script Logic ---

Write-Host "--- XML File Splitter (Dynamic Suffix and Filtering) ---"
Write-Host "Initial URL: $XmlUrl"
Write-Host "File Specification: $FileSpec" -ForegroundColor Yellow

# 1. Correct the XML URL for archive.org path
if ($XmlUrl.StartsWith($ArchiveDetailsPrefix)) {
    $XmlUrl = $XmlUrl -replace [regex]::Escape($ArchiveDetailsPrefix), $ArchiveDownloadPrefix
    Write-Host "URL corrected for archive.org (changed /details/ to /download/)" -ForegroundColor Green
}

# 2. Dynamically determine and append the required file suffix
try {
    # Normalize the URL before extracting the folder name
    $NormalizedUrl = $XmlUrl.TrimEnd('/')

    # Extract the name of the ending folder (e.g., 'peg-cat-full-series')
    # Use [uri] object on the normalized URL to get the segment that is the identifier
    $UriObjectForPath = New-Object -TypeName System.Uri -ArgumentList $NormalizedUrl
    $Segments = $UriObjectForPath.Segments
    
    # The identifier should be the last non-empty segment
    $FolderName = ($Segments[-1]).Trim('/')
    
    if ([string]::IsNullOrWhiteSpace($FolderName)) {
        throw "Could not determine folder name for suffix creation."
    }

    $RequiredSuffix = "$FolderName$FileSuffix"

    # Check if the URL already contains the required file suffix
    if (-not $XmlUrl.EndsWith($RequiredSuffix)) {
        # If the URL already ends with the identifier but no file name, append the filename
        if ($XmlUrl.EndsWith($FolderName)) {
            $XmlUrl += "/$RequiredSuffix"
        } 
        # If the URL ends in something else (e.g., a trailing slash), append the identifier and then the file name
        else {
             # This handles cases where the URL might be pointing to a different file or has complex structure, 
             # but for archive.org URLs, the simplest fix is often best. Let's rely on the EndsWith("_files.xml") check
             # to be the primary differentiator.
             throw "URL structure does not seem to point to an identifier folder."
        }
    }
    
    Write-Host "URL corrected to: $XmlUrl" -ForegroundColor Green

} catch {
    Write-Host "ERROR in dynamic suffix generation. Defaulting to original URL structure." -ForegroundColor Red
    # Fallback/Error case, but the logic should handle the common structure.
    # We continue with the current $XmlUrl as a last resort.
}

# 3. Parse the final URL to extract all components
try {
    # Use the [uri] type accelerator on the final corrected URL
    $UriObject = New-Object -TypeName System.Uri -ArgumentList $XmlUrl
    
    # 3a. Get the base for the stream URL (e.g., "https://archive.org")
    $StreamUrlBase = "$($UriObject.Scheme)://$($UriObject.Authority)"
    
    # 3b. Get the path prefix (e.g., "/download/peg-cat-full-series/")
    $SourcePath = $UriObject.AbsolutePath
    # Path is the directory containing the XML file, so we use Split-Path -Parent twice
    # Example: /download/peg-cat-full-series/peg-cat-full-series_files.xml -> /download/peg-cat-full-series/
    $SourcePathPrefix = Split-Path -Path $SourcePath -Parent
    
    # Ensure the prefix ends with a forward slash (/)
    if (-not $SourcePathPrefix.EndsWith('/')) {
        $SourcePathPrefix += '/'
    }
    
    Write-Host "Stream URL Base: $StreamUrlBase" -ForegroundColor Cyan
    
} catch {
    Write-Host "ERROR in final URL parsing." -ForegroundColor Red
    return
}

# 4. Create the output directory
if (-not (Test-Path -Path $OutputDirectory)) {
    Write-Host "Creating output directory: $OutputDirectory"
    New-Item -Path $OutputDirectory -ItemType Directory | Out-Null
}

# 5. Download and Parse the XML content
Write-Host "Downloading and parsing XML content..."
try {
    [xml]$XmlData = Invoke-RestMethod -Uri $XmlUrl
}
catch {
    Write-Host "ERROR: Could not retrieve XML from $XmlUrl. $($_.Exception.Message)" -ForegroundColor Red
    return
}

# 6. Select the target nodes/objects
try {
    $Nodes = Select-Xml -Xml $XmlData -XPath $XPath
}
catch {
    Write-Host "ERROR: Failed to parse XML structure. Check the XPath query: '$XPath'" -ForegroundColor Red
    return
}

# 7. Loop through each selected node and write the file
$FileCount = 0
Write-Host "Found $($Nodes.Count) total objects. Applying filter..."

foreach ($Node in $Nodes) {
    $FileNameBase = $Node.Node.$NameAttribute

    if (-not [string]::IsNullOrWhiteSpace($FileNameBase)) {
        
        # *** FILTERING LOGIC ***
        if ($FileNameBase -like $FileSpec) {
            
            # --- Generate File Content (FULL URL) ---
            # Content = Scheme + Host + Path Prefix + File Name Base
            $Content = "$StreamUrlBase$SourcePathPrefix$FileNameBase"

            # --- Normalization Step ---
            # Ensure final path uses only forward slashes (/)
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