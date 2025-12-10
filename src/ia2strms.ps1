<#
.SYNOPSIS
Splits an online XML file, filtering objects by a wildcard filespec before creating .strm files.
The content of the .strm file is a fully URL-escaped path.

.DESCRIPTION
This script first corrects the base of the XmlUrl for archive.org and dynamically determines
the required XML filename. It retrieves the XML, selects all <file> nodes, and creates a
separate .strm file only if the object's 'name' attribute matches the provided wildcard pattern.
The final URL written to the .strm file has spaces and special characters properly URL-escaped.

.PARAMETER XmlUrl
The URL of the remote XML file to be downloaded and processed.

.PARAMETER FileSpec
The wildcard pattern used to match the 'name' attribute of the XML objects (e.g., 'video*.mp4').

.EXAMPLE
# Corrects the URL and processes files, escaping any spaces in filenames (e.g., "My File.mp4" becomes "My%20File.mp4").
.\Split-XmlWithUrlPrefix.ps1 -XmlUrl "https://archive.org/details/peg-cat-full-series" -FileSpec "*.mp4"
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

Write-Host "--- XML File Splitter (Dynamic Suffix and URL Escaping) ---"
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

    # Extract the name of the ending folder
    $UriObjectForPath = New-Object -TypeName System.Uri -ArgumentList $NormalizedUrl
    $Segments = $UriObjectForPath.Segments
    
    $FolderName = ($Segments[-1]).Trim('/')
    
    if ([string]::IsNullOrWhiteSpace($FolderName)) {
        throw "Could not determine folder name for suffix creation."
    }

    $RequiredSuffix = "$FolderName$FileSuffix"

    # Check if the URL already ends with the required file suffix
    if (-not $XmlUrl.EndsWith($RequiredSuffix)) {
        # Construct the suffix path (e.g., /peg-cat-full-series_files.xml)
        $FinalSuffixPath = "/$RequiredSuffix"
        
        # Check if the URL ends with the identifier path segment (e.g., .../peg-cat-full-series)
        if ($XmlUrl.EndsWith($FolderName)) {
            $XmlUrl += $FinalSuffixPath
        } 
        else {
             throw "URL structure does not seem to point to an identifier folder."
        }
    }
    
    Write-Host "URL corrected to: $XmlUrl" -ForegroundColor Green

} catch {
    Write-Host "ERROR in dynamic suffix generation: $($_.Exception.Message). Continuing with original URL." -ForegroundColor Red
    # Revert to original URL to avoid breaking the script completely if the path structure is unexpected
    $XmlUrl = $MyInvocation.BoundParameters['XmlUrl']
}

# 3. Parse the final URL to extract all components
try {
    # Use the [uri] type accelerator on the final corrected URL
    $UriObject = New-Object -TypeName System.Uri -ArgumentList $XmlUrl
    
    # 3a. Get the base for the stream URL (e.g., "https://archive.org")
    $StreamUrlBase = "$($UriObject.Scheme)://$($UriObject.Authority)"
    
    # 3b. Get the path prefix (e.g., "/download/peg-cat-full-series/")
    # Path is the directory containing the XML file
    $SourcePath = $UriObject.AbsolutePath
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
            
            # --- URL Escaping Correction ---
            # Escape the filename portion to handle spaces and special characters (e.g., "My File.mp4" -> "My%20File.mp4")
            $EscapedFileName = [System.Uri]::EscapeUriString($FileNameBase)
            
            # --- Generate File Content (FULL URL) ---
            # Content = Scheme + Host + Path Prefix + Escaped File Name
            $Content = "$StreamUrlBase$SourcePathPrefix$EscapedFileName"

            # --- Final Normalization ---
            # Ensure final path uses only forward slashes (/)
            $Content = $Content -replace '[/\\]', $TargetSeparator
            
            # Sanitize the name for use as a filename (local filename is not escaped, only the URL content)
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