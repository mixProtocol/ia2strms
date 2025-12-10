<#
.SYNOPSIS
For a given Internet Archive item (iaItem), this script creates a folder of .strm files (based on the iaItem's _files.xml) that match a given wildcard-enabled filespec.

.DESCRIPTION
This script first corrects the base of the XmlUrl for archive.org and dynamically determines
the required XML filename. It retrieves the XML, selects all <file> nodes, and creates a
separate .strm file only if the object's 'name' attribute matches the provided wildcard pattern.
The output .strm files (containing fully URL-escaped paths) are placed in a subfolder named
after the item identifier.

.PARAMETER XmlUrl
The URL of the remote XML file to be downloaded and processed. This URL should point to the
Internet Archive item identifier (e.g., https://archive.org/details/IDENTIFIER).

.PARAMETER FileSpec
The wildcard pattern used to match the 'name' attribute of the XML objects (e.g., 'video*.mp4').

.EXAMPLE
# Output files go into .\StreamFiles\peg-cat-full-series\
.\ia2strms.ps1 -XmlUrl "https://archive.org/details/peg-cat-full-series" -FileSpec "*.mp4"
#>
param(
    [Parameter(Mandatory=$true)]
    [string]$XmlUrl,

    [Parameter(Mandatory=$true)]
    [string]$FileSpec
)

# --- Configuration Variables ---
$BaseOutputDirectory = Join-Path -Path (Split-Path -Parent $MyInvocation.MyCommand.Definition) -ChildPath "StreamFiles"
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

# 2. Dynamically determine FolderName, append required file suffix, and set final OutputDirectory
try {
    # Normalize the URL before extracting the folder name
    $NormalizedUrl = $XmlUrl.TrimEnd('/')

    # Extract the name of the ending folder (identifier)
    $UriObjectForPath = New-Object -TypeName System.Uri -ArgumentList $NormalizedUrl
    $Segments = $UriObjectForPath.Segments
    
    $FolderName = ($Segments[-1]).Trim('/')
    
    if ([string]::IsNullOrWhiteSpace($FolderName)) {
        throw "Could not determine folder name for suffix creation."
    }

    $RequiredSuffix = "$FolderName$FileSuffix"

    # Set the final output directory based on the identifier name
    $OutputDirectory = Join-Path -Path $BaseOutputDirectory -ChildPath $FolderName
    
    # Check if the URL already ends with the required file suffix
    if (-not $XmlUrl.EndsWith($RequiredSuffix)) {
        $FinalSuffixPath = "/$RequiredSuffix"
        
        if ($XmlUrl.EndsWith($FolderName)) {
            $XmlUrl += $FinalSuffixPath
        } 
        else {
             throw "URL structure does not point to an identifier folder. Cannot append suffix."
        }
    }
    
    Write-Host "URL corrected to: $XmlUrl" -ForegroundColor Green

} catch {
    Write-Host "ERROR in dynamic path generation: $($_.Exception.Message). Continuing with current settings." -ForegroundColor Red
    $OutputDirectory = $BaseOutputDirectory # Fallback to default StreamFiles folder
    $XmlUrl = $MyInvocation.BoundParameters['XmlUrl']
}

# 3. Parse the final URL to extract all components
try {
    $UriObject = New-Object -TypeName System.Uri -ArgumentList $XmlUrl
    $StreamUrlBase = "$($UriObject.Scheme)://$($UriObject.Authority)"
    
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

# 4. Create the final output directory (including the subfolder)
if (-not (Test-Path -Path $OutputDirectory)) {
    Write-Host "Creating output directory: $OutputDirectory"
    New-Item -Path $OutputDirectory -ItemType Directory -Force | Out-Null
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
            
            # Escape the filename portion for valid URL content
            $EscapedFileName = [System.Uri]::EscapeUriString($FileNameBase)
            
            # --- Generate File Content (FULL URL) ---
            $Content = "$StreamUrlBase$SourcePathPrefix$EscapedFileName"

            # --- Final Normalization ---
            # Ensure final path uses only forward slashes (/)
            $Content = $Content -replace '[/\\]', $TargetSeparator
            
            # Sanitize the name for use as the local filename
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